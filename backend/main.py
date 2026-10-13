from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from database import db
import schemas
import asyncpg
from datetime import time

app = FastAPI(title="Smart Class Display API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["http://localhost:3000", "http://localhost:5173", "http://localhost:4173"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.on_event("startup")
async def startup_event():
    await db.connect()

@app.on_event("shutdown")
async def shutdown_event():
    await db.disconnect()

@app.get("/timetable/{batch_id}", response_model=list[schemas.TimetableEntry])
async def get_timetable(batch_id: str):
    # Retrieve the group_id for this batch
    batch_record = await db.fetch("SELECT group_id FROM batch WHERE batch_id = $1", batch_id)
    if not batch_record:
        raise HTTPException(status_code=404, detail="Batch not found")
    
    group_id = batch_record[0]['group_id']
    
    query = """
        SELECT * FROM v_timetable_full
        WHERE batch_id = $1 OR (group_id = $2 AND session_type = 'L')
        ORDER BY day_of_week, start_time
    """
    records = await db.fetch(query, batch_id, group_id)
    return [dict(r) for r in records]

@app.get("/free-slots", response_model=list[schemas.FreeSlot])
async def get_free_slots(batch_ids: list[str] = Query(...)):
    batch_records = await db.fetch("SELECT batch_id, group_id FROM batch WHERE batch_id = ANY($1)", batch_ids)
    if not batch_records:
        raise HTTPException(status_code=404, detail="Batches not found")
    
    group_ids = list({r['group_id'] for r in batch_records})
    
    occupied_records = await db.fetch("""
        SELECT day_of_week, slot_no, session_type
        FROM timetable
        WHERE batch_id = ANY($1) OR (group_id = ANY($2) AND session_type = 'L')
    """, batch_ids, group_ids)
    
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
        raise HTTPException(status_code=400, detail=f"Booking failed: {str(e)}")
