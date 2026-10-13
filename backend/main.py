from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from database import db
import schemas
import asyncpg
from datetime import time
from typing import Optional, List

app = FastAPI(title="Smart Class Display API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000", "http://localhost:5173", "http://localhost:4173"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

def normalize_batch_id(batch_id: str) -> str:
    """
    Normalizes batch input, converting numeric sub-section aliases to letters:
    1 -> A, 2 -> B, 3 -> C, 4 -> D, etc.
    Only the last character (the sub-section part) is converted if it is numeric.
    e.g.:
      '1A11' -> '1A1A'
      '1A12' -> '1A1B'
      '2X11' -> '2X1A'
      '3C22' -> '3C2B'
      '1A1A' -> '1A1A'
    """
    if not batch_id:
        return batch_id
    b = batch_id.strip().upper()
    if len(b) >= 4 and b[-1].isdigit():
        digit = int(b[-1])
        if 1 <= digit <= 26:
            sub_sec = chr(ord('A') + digit - 1)
            b = b[:-1] + sub_sec
    return b

@app.on_event("startup")
async def startup_event():
    await db.connect()

@app.on_event("shutdown")
async def shutdown_event():
    await db.disconnect()

@app.get("/batch/{batch_id}/electives", response_model=schemas.BatchElectivesResponse)
async def get_batch_electives(batch_id: str):
    canonical_id = normalize_batch_id(batch_id)
    batch_record = await db.fetchrow("SELECT batch_id, group_id, year, branch FROM batch WHERE batch_id = $1", canonical_id)
    if not batch_record:
        # Try raw
        batch_record = await db.fetchrow("SELECT batch_id, group_id, year, branch FROM batch WHERE batch_id = $1", batch_id.strip().upper())
        if not batch_record:
            raise HTTPException(status_code=404, detail=f"Batch '{batch_id}' not found")
        canonical_id = batch_record['batch_id']

    branch = batch_record['branch']
    year = batch_record['year']
    group_id = batch_record['group_id']

    # Query elective baskets for this branch/program
    rows = await db.fetch("""
        SELECT ce.basket_name, ce.course_id, ce.focus_area, COALESCE(c.course_name, '') as course_name
        FROM course_elective ce
        LEFT JOIN course c ON ce.course_id = c.course_id
        WHERE ce.program = $1
        ORDER BY ce.basket_name, ce.course_id
    """, branch)

    # If no program-specific rows, look up by branch aliases or generic
    if not rows and branch in ('GROUP A', 'GROUP B'):
        rows = []

    baskets_dict = {}
    for r in rows:
        bname = r['basket_name']
        if bname not in baskets_dict:
            baskets_dict[bname] = []
        baskets_dict[bname].append(schemas.ElectiveOption(
            course_id=r['course_id'],
            course_name=r['course_name'],
            focus_area=r['focus_area']
        ))

    baskets = [
        schemas.ElectiveBasket(basket_name=bname, courses=courses)
        for bname, courses in baskets_dict.items()
    ]

    return schemas.BatchElectivesResponse(
        batch_id=batch_id,
        canonical_batch_id=canonical_id,
        year=year,
        branch=branch,
        group_id=group_id,
        baskets=baskets
    )

@app.get("/timetable/{batch_id}", response_model=list[schemas.TimetableEntry])
async def get_timetable(batch_id: str, electives: Optional[str] = Query(None, description="Comma-separated chosen elective course IDs")):
    canonical_id = normalize_batch_id(batch_id)
    
    # Retrieve the group_id for this batch
    batch_record = await db.fetch("SELECT group_id, branch, year FROM batch WHERE batch_id = $1", canonical_id)
    if not batch_record:
        # Try raw batch_id if normalization was not matching
        batch_record = await db.fetch("SELECT group_id, branch, year FROM batch WHERE batch_id = $1", batch_id.strip().upper())
        if not batch_record:
            raise HTTPException(status_code=404, detail=f"Batch '{batch_id}' not found")
        canonical_id = batch_id.strip().upper()
    
    group_id = batch_record[0]['group_id']
    branch = batch_record[0]['branch']
    
    query = """
        SELECT * FROM v_timetable_full
        WHERE batch_id = $1 OR (group_id = $2 AND session_type = 'L')
        ORDER BY day_of_week, start_time
    """
    records = await db.fetch(query, canonical_id, group_id)
    
    # Fetch all elective mappings for this program/branch
    elective_records = await db.fetch("""
        SELECT ce.basket_name, ce.course_id, ce.focus_area, COALESCE(c.course_name, '') as course_name
        FROM course_elective ce
        LEFT JOIN course c ON ce.course_id = c.course_id
        WHERE ce.program = $1
    """, branch)
    
    # Also fetch all electives globally as fallback
    global_elective_records = await db.fetch("""
        SELECT DISTINCT ce.basket_name, ce.course_id, ce.focus_area, COALESCE(c.course_name, '') as course_name
        FROM course_elective ce
        LEFT JOIN course c ON ce.course_id = c.course_id
    """)

    course_to_basket = {}
    basket_courses = {}
    course_name_map = {}

    for r in (elective_records if elective_records else global_elective_records):
        cid = r['course_id']
        bname = r['basket_name']
        course_to_basket[cid] = bname
        course_name_map[cid] = r['course_name']
        if bname not in basket_courses:
            basket_courses[bname] = []
        basket_courses[bname].append({
            'course_id': cid,
            'course_name': r['course_name'],
            'focus_area': r['focus_area']
        })

    # User selected electives
    chosen_set = set()
    if isinstance(electives, str) and electives.strip():
        chosen_set = {c.strip().upper() for c in electives.split(",") if c.strip()}

    result = []
    for r in records:
        entry = dict(r)
        cid = entry['course_id']
        
        # Check if course is in elective baskets or matches elective courses
        is_elec = cid in course_to_basket
        bname = course_to_basket.get(cid)
        
        entry['is_elective'] = is_elec
        entry['basket_name'] = bname
        
        if is_elec and bname:
            entry['elective_options'] = basket_courses.get(bname, [])
            
            # Check if user has chosen an elective belonging to this basket
            matched_chosen = None
            for c in chosen_set:
                if c in course_to_basket and course_to_basket[c] == bname:
                    matched_chosen = c
                    break
            
            if matched_chosen:
                entry['chosen_course_id'] = matched_chosen
                entry['chosen_course_name'] = course_name_map.get(matched_chosen, matched_chosen)
            else:
                entry['chosen_course_id'] = None
                entry['chosen_course_name'] = None
        else:
            entry['elective_options'] = None
            entry['chosen_course_id'] = None
            entry['chosen_course_name'] = None
            
        result.append(entry)

    return result

@app.get("/free-slots", response_model=list[schemas.FreeSlot])
async def get_free_slots(batch_ids: list[str] = Query(...)):
    # Normalize batch IDs
    canonical_batch_ids = [normalize_batch_id(b) for b in batch_ids]
    
    batch_records = await db.fetch("SELECT batch_id, group_id FROM batch WHERE batch_id = ANY($1)", canonical_batch_ids)
    if not batch_records:
        raise HTTPException(status_code=404, detail="Batches not found")
    
    group_ids = list({r['group_id'] for r in batch_records})
    
    occupied_records = await db.fetch("""
        SELECT day_of_week, slot_no, session_type
        FROM timetable
        WHERE batch_id = ANY($1) OR (group_id = ANY($2) AND session_type = 'L')
    """, canonical_batch_ids, group_ids)
    
    occupied = set()
    for r in occupied_records:
        day = r['day_of_week'].upper()
        s_no = r['slot_no']
        occupied.add((day, s_no))
        if r['session_type'] in ('P', 'T'):
            occupied.add((day, s_no + 1))
    
    days = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY"]
    slots_definition = {
        1: ("08:00:00", "08:50:00"),
        2: ("08:50:00", "09:40:00"),
        3: ("09:40:00", "10:30:00"),
        4: ("10:30:00", "11:20:00"),
        5: ("11:20:00", "12:10:00"),
        6: ("12:10:00", "13:00:00"),
        7: ("13:00:00", "13:50:00"),
        8: ("13:50:00", "14:40:00"),
        9: ("14:40:00", "15:30:00"),
        10: ("15:30:00", "16:20:00"),
        11: ("16:20:00", "17:10:00"),
    }
    
    free_slots = []
    for day in days:
        for slot_no, times in slots_definition.items():
            if (day, slot_no) not in occupied:
                start_h, start_m, start_s = map(int, times[0].split(':'))
                end_h, end_m, end_s = map(int, times[1].split(':'))
                free_slots.append(schemas.FreeSlot(
                    day_of_week=day,
                    slot_no=slot_no,
                    start_time=time(start_h, start_m, start_s),
                    end_time=time(end_h, end_m, end_s)
                ))
    return free_slots

@app.get("/rooms/free", response_model=list[schemas.FreeRoom])
async def get_free_rooms(day: str, slot: int):
    try:
        query = """
            SELECT classroom_id, capacity, block 
            FROM classroom 
            WHERE classroom_id NOT IN (
                SELECT classroom_id FROM timetable 
                WHERE UPPER(day_of_week) = $1 AND classroom_id IS NOT NULL AND (
                    slot_no = $2 OR 
                    (slot_no = $3 AND session_type IN ('P', 'T'))
                )
            )
            ORDER BY block, classroom_id
        """
        records = await db.fetch(query, day.upper(), slot, slot - 1)
        return [dict(r) for r in records]
    except Exception as e:
        import traceback
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=str(e))

@app.get("/faculty/{faculty_code}", response_model=list[schemas.FacultyClass])
async def get_faculty_classes(faculty_code: str):
    query = """
        SELECT * FROM v_timetable_full
        WHERE faculty_code = $1
        ORDER BY day_of_week, start_time
    """
    records = await db.fetch(query, faculty_code)
    return [dict(r) for r in records]

@app.post("/booking", response_model=schemas.BookingResponse)
async def create_booking(booking: schemas.BookingRequest):
    try:
        await db.execute(
            "CALL sp_book_room($1, $2, $3, $4, $5, $6)",
            booking.faculty_code,
            booking.classroom_id,
            booking.booking_date,
            booking.start_time,
            booking.end_time,
            booking.reason
        )
        return schemas.BookingResponse(status="SUCCESS", message="Room booked successfully.")
    except asyncpg.exceptions.RaiseError as e:
        raise HTTPException(status_code=409, detail=str(e))
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))
