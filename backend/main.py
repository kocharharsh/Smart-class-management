from fastapi import FastAPI, HTTPException, Query
from fastapi.middleware.cors import CORSMiddleware
from database import db
import schemas
import asyncpg
import re
import os
from datetime import time
from typing import Optional, List

app = FastAPI(title="Smart Class Display API")

cors_env = os.getenv("CORS_ORIGINS", "")
if cors_env.strip() == "*":
    origins = ["*"]
elif cors_env.strip():
    origins = [o.strip() for o in cors_env.split(",") if o.strip()]
else:
    origins = [
        "http://localhost:3000",
        "http://localhost:5173",
        "http://localhost:4173",
        "http://127.0.0.1:5173",
    ]

app.add_middleware(
    CORSMiddleware,
    allow_origins=origins if origins != ["*"] else ["*"],
    allow_credentials=True if origins != ["*"] else False,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.api_route("/health", methods=["GET", "HEAD"], tags=["Health"])
async def health_check():
    return {"status": "healthy", "app": "class_manager"}

REVERSE_BRANCH_MAP = {
    "COPC": "Q",
    "COSE": "P",
    "COBS": "R",
    "AIML": "X",
    "COE": "C",
    "ENC": "O",
    "ELE": "D",
    "EIC": "E",
    "ECE": "F",
    "MEE": "H",
    "MEC": "I",
    "CHE": "A",
    "CIE": "B",
    "BT": "G",
    "BME": "J",
    "EVD": "V",
    "EEC": "S",
    "CCA": "U"
}

def normalize_batch_id(batch_id: str) -> str:
    """
    Normalizes batch input:
    1. Replaces branch abbreviations (e.g., 3COE1 -> 3C1, 2ENC11 -> 2O1A).
    2. Converts numeric sub-section aliases to letters:
       1 -> A, 2 -> B, 3 -> C, 4 -> D, etc.
    e.g.:
      '1A11' -> '1A1A'
      '3COE1' -> '3C1'
      '3COE11' -> '3C1A'
      '2ENC1' -> '2O1'
      '2X11' -> '2X1A'
      '3C1' -> '3C1'
    """
    if not batch_id:
        return batch_id
    b = batch_id.strip().upper()
    for branch, code in REVERSE_BRANCH_MAP.items():
        if branch in b:
            b = b.replace(branch, code)
            break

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
    raw_id = batch_id.strip().upper()

    batch_record = await db.fetchrow(
        "SELECT batch_id, group_id, year, branch FROM batch WHERE batch_id = $1 OR batch_id = $2",
        canonical_id, raw_id
    )

    if batch_record:
        branch = batch_record['branch']
        year = batch_record['year']
        group_id = batch_record['group_id']
        canonical_id = batch_record['batch_id']
    else:
        # Fallback: check if it's a lecture group (e.g. 1A1, 2C1, 3C1, 1X1)
        group_record = await db.fetchrow(
            "SELECT group_id, year, branch FROM lecture_group WHERE group_id = $1 OR group_id = $2",
            canonical_id, raw_id
        )
        if group_record:
            branch = group_record['branch']
            year = group_record['year']
            group_id = group_record['group_id']
            canonical_id = group_id
        else:
            raise HTTPException(status_code=404, detail=f"Batch or group '{batch_id}' not found")

    # Current semester in the July-Dec term
    current_semester = 5 if year == 3 else (7 if year == 4 else (year * 2 - 1))

    # Query elective courses for this branch/program
    rows = await db.fetch("""
        SELECT ce.bucket_name, ce.elective_type, ce.semester, ce.elective_label, ce.course_id, ce.focus_area,
               COALESCE(c.course_name, '') as course_name
        FROM course_elective ce
        LEFT JOIN course c ON ce.course_id = c.course_id
        WHERE ce.program = $1
        ORDER BY ce.bucket_name, ce.semester, ce.course_id
    """, branch)

    # If no program-specific rows, look up by GLOBAL or COE
    if not rows:
        rows = await db.fetch("""
            SELECT ce.bucket_name, ce.elective_type, ce.semester, ce.elective_label, ce.course_id, ce.focus_area,
                   COALESCE(c.course_name, '') as course_name
            FROM course_elective ce
            LEFT JOIN course c ON ce.course_id = c.course_id
            WHERE ce.program = 'GLOBAL' OR ce.program = 'COE'
            ORDER BY ce.bucket_name, ce.semester, ce.course_id
        """)

    buckets_map = {}
    general_courses = []

    for r in rows:
        etype = r['elective_type']
        bname = r['bucket_name']
        sem = r['semester']
        lbl = r['elective_label'] or (f"Elective (Sem {sem})" if sem else "Elective")
        opt = schemas.ElectiveOption(
            course_id=r['course_id'],
            course_name=r['course_name'],
            focus_area=r['focus_area'],
            semester=sem,
            elective_label=lbl
        )

        if etype == 'GENERAL' or bname == 'GENERIC ELECTIVE':
            if not any(g.course_id == opt.course_id for g in general_courses):
                general_courses.append(opt)
        else:
            if bname not in buckets_map:
                buckets_map[bname] = {}
            if sem not in buckets_map[bname]:
                buckets_map[bname][sem] = {
                    'label': lbl,
                    'courses': []
                }
            buckets_map[bname][sem]['courses'].append(opt)

    main_buckets = []
    for bname, sems in buckets_map.items():
        # Find active course for current semester
        active_opt = None
        if current_semester in sems and sems[current_semester]['courses']:
            active_opt = sems[current_semester]['courses'][0]
        elif sems:
            first_sem = sorted(sems.keys())[0]
            active_opt = sems[first_sem]['courses'][0]

        upcoming = []
        for s in sorted(sems.keys()):
            upcoming.append(schemas.SemesterCourses(
                semester=s,
                elective_label=sems[s]['label'],
                courses=sems[s]['courses']
            ))

        main_buckets.append(schemas.MainElectiveBucket(
            bucket_name=bname,
            active_course=active_opt,
            upcoming_semesters=upcoming
        ))

    # Legacy baskets for backwards compatibility
    legacy_baskets = []
    if main_buckets:
        legacy_baskets.append(schemas.ElectiveBasket(
            basket_name="MAIN ELECTIVE (BUCKET)",
            courses=[b.active_course for b in main_buckets if b.active_course]
        ))
    if general_courses:
        legacy_baskets.append(schemas.ElectiveBasket(
            basket_name="GENERIC ELECTIVE",
            courses=general_courses
        ))

    return schemas.BatchElectivesResponse(
        batch_id=batch_id,
        canonical_batch_id=canonical_id,
        year=year,
        branch=branch,
        group_id=group_id,
        current_semester=current_semester,
        main_elective_buckets=main_buckets,
        general_elective_courses=general_courses,
        baskets=legacy_baskets
    )

@app.get("/timetable/{batch_id}", response_model=list[schemas.TimetableEntry])
async def get_timetable(batch_id: str, electives: Optional[str] = Query(None, description="Comma-separated chosen elective course IDs or bucket names")):
    canonical_id = normalize_batch_id(batch_id)
    raw_id = batch_id.strip().upper()
    
    is_group_query = False
    batch_record = await db.fetch("SELECT batch_id, group_id, branch, year FROM batch WHERE batch_id = $1 OR batch_id = $2", canonical_id, raw_id)
    if batch_record:
        canonical_id = batch_record[0]['batch_id']
        group_id = batch_record[0]['group_id']
        branch = batch_record[0]['branch']
        year = batch_record[0]['year']
    else:
        # Check if it's a lecture group
        group_record = await db.fetch("SELECT group_id, branch, year FROM lecture_group WHERE group_id = $1 OR group_id = $2", canonical_id, raw_id)
        if group_record:
            is_group_query = True
            canonical_id = group_record[0]['group_id']
            group_id = group_record[0]['group_id']
            branch = group_record[0]['branch']
            year = group_record[0]['year']
        else:
            raise HTTPException(status_code=404, detail=f"Batch or group '{batch_id}' not found")
    
    current_semester = 5 if year == 3 else (7 if year == 4 else (year * 2 - 1))
    
    if is_group_query:
        query = """
            SELECT * FROM v_timetable_full
            WHERE (group_id = $1 OR batch_id IN (SELECT batch_id FROM batch WHERE group_id = $1))
              AND NOT (
                  session_type = 'L'
                  AND EXISTS (
                      SELECT 1 FROM timetable t3
                      WHERE (t3.group_id = v_timetable_full.group_id OR t3.batch_id LIKE v_timetable_full.group_id || '%')
                        AND t3.day_of_week = v_timetable_full.day_of_week
                        AND t3.slot_no = v_timetable_full.slot_no
                        AND t3.course_id = v_timetable_full.course_id
                        AND t3.session_type = 'P'
                  )
              )
            ORDER BY day_of_week, start_time
        """
        records = await db.fetch(query, group_id)
    else:
        query = """
            SELECT * FROM v_timetable_full
            WHERE (
                batch_id = $1 
                OR (group_id = $2 AND session_type = 'L'
                    AND NOT EXISTS (
                        SELECT 1 FROM timetable t2 
                        WHERE t2.batch_id = $1 
                          AND t2.day_of_week = v_timetable_full.day_of_week 
                          AND t2.slot_no = v_timetable_full.slot_no
                    )
                    AND NOT EXISTS (
                        SELECT 1 FROM timetable t3
                        WHERE (t3.group_id = v_timetable_full.group_id OR t3.batch_id LIKE v_timetable_full.group_id || '%')
                          AND t3.day_of_week = v_timetable_full.day_of_week
                          AND t3.slot_no = v_timetable_full.slot_no
                          AND t3.course_id = v_timetable_full.course_id
                          AND t3.session_type = 'P'
                    )
                )
                OR (group_id = $2 AND session_type = 'P' AND course_id IN (SELECT course_id FROM course_elective))
            )
            ORDER BY day_of_week, start_time
        """
        records = await db.fetch(query, canonical_id, group_id)

    seen = set()
    deduped_records = []
    for r in records:
        key = (r['day_of_week'], r['slot_no'], r['course_id'], r['session_type'], r['classroom_id'])
        if key not in seen:
            seen.add(key)
            deduped_records.append(r)
    records = deduped_records
    
    # Fetch all elective mappings for this program/branch
    elective_records = await db.fetch("""
        SELECT ce.bucket_name, ce.elective_type, ce.semester, ce.elective_label, ce.basket_name, ce.course_id, ce.focus_area,
               COALESCE(c.course_name, '') as course_name
        FROM course_elective ce
        LEFT JOIN course c ON ce.course_id = c.course_id
        WHERE ce.program = $1
    """, branch)
    
    # Also fetch all electives globally as fallback
    global_elective_records = await db.fetch("""
        SELECT DISTINCT ce.bucket_name, ce.elective_type, ce.semester, ce.elective_label, ce.basket_name, ce.course_id, ce.focus_area,
               COALESCE(c.course_name, '') as course_name
        FROM course_elective ce
        LEFT JOIN course c ON ce.course_id = c.course_id
    """)

    chosen_set = set()
    if isinstance(electives, str) and electives.strip():
        for item in electives.split(","):
            c = item.strip()
            if c:
                chosen_set.add(c.upper())

    course_to_info = {}
    course_name_map = {}
    bucket_active_courses = {}

    for r in (elective_records if elective_records else global_elective_records):
        cid = r['course_id']
        bname = r['bucket_name']
        sem = r['semester']
        course_name_map[cid] = r['course_name']
        course_to_info[cid] = r

        # Map bucket names to course IDs for current semester
        if sem == current_semester and bname:
            bucket_active_courses[bname.upper()] = cid

    # If the user passed a bucket name in chosen_set, expand to its active course
    for b_upper, cid in bucket_active_courses.items():
        if b_upper in chosen_set:
            chosen_set.add(cid.upper())

    chosen_types = set()
    for cid in chosen_set:
        info = course_to_info.get(cid)
        if info and info.get('elective_type'):
            chosen_types.add(info['elective_type'])

    result = []
    for r in records:
        entry = dict(r)
        cid = entry['course_id']
        
        info = course_to_info.get(cid)
        is_elec = info is not None
        
        entry['is_elective'] = is_elec
        
        if is_elec:
            etype = info['elective_type']
            entry['elective_type'] = etype
            entry['bucket_name'] = info['bucket_name']
            entry['basket_name'] = info['basket_name']
            is_chosen = cid.upper() in chosen_set
            entry['is_chosen'] = is_chosen

            # If user has made an elective choice for this elective type (e.g. MAIN or GENERAL)
            # and this course is NOT chosen, DO NOT include it in the timetable!
            if chosen_set and (etype in chosen_types) and not is_chosen:
                continue

            if is_chosen:
                entry['chosen_course_id'] = cid
                entry['chosen_course_name'] = course_name_map.get(cid, cid)
            else:
                entry['chosen_course_id'] = None
                entry['chosen_course_name'] = None
        else:
            entry['elective_type'] = None
            entry['bucket_name'] = None
            entry['basket_name'] = None
            entry['elective_options'] = None
            entry['chosen_course_id'] = None
            entry['chosen_course_name'] = None
            entry['is_chosen'] = False
            
        result.append(entry)

    return result

@app.get("/free-slots", response_model=list[schemas.FreeSlot])
async def get_free_slots(
    batch_ids: Optional[list[str]] = Query(None, description="Batch IDs, lecture group IDs, or faculty codes"),
    faculty_codes: Optional[list[str]] = Query(None, description="Explicit faculty codes to consider"),
    include_faculty: bool = Query(False, description="Whether to also consider the schedule of all faculty who teach the selected batches/groups")
):
    # 1. Expand comma-separated values and trim from both batch_ids and faculty_codes
    raw_inputs = []
    if batch_ids and isinstance(batch_ids, list):
        for item in batch_ids:
            for part in str(item).split(","):
                p = part.strip().upper()
                if p:
                    raw_inputs.append((p, 'auto'))
                    
    if faculty_codes and isinstance(faculty_codes, list):
        for item in faculty_codes:
            for part in str(item).split(","):
                p = part.strip().upper()
                if p:
                    raw_inputs.append((p, 'faculty'))
                
    if not raw_inputs:
        raise HTTPException(status_code=400, detail="Please provide at least one batch ID, group ID, or faculty code.")

    if not isinstance(include_faculty, bool):
        include_faculty = False

    resolved_batches = set()
    resolved_groups = set()
    resolved_faculties = set()
    unresolved_inputs = []

    for inp, source_hint in raw_inputs:
        norm = normalize_batch_id(inp)
        
        # If explicitly flagged as faculty, look in instructor and timetable
        if source_hint == 'faculty':
            f_rows = await db.fetch("""
                SELECT faculty_code FROM instructor 
                WHERE UPPER(faculty_code) = $1 OR UPPER(faculty_code) = $2
            """, inp, norm)
            if f_rows:
                resolved_faculties.add(f_rows[0]['faculty_code'].upper())
                continue
            t_f = await db.fetch("""
                SELECT DISTINCT faculty_code FROM timetable 
                WHERE UPPER(faculty_code) = $1 OR UPPER(faculty_code) = $2
            """, inp, norm)
            if t_f and t_f[0]['faculty_code']:
                resolved_faculties.add(t_f[0]['faculty_code'].upper())
                continue
            unresolved_inputs.append(inp)
            continue
        
        # Check if it's a specific batch in batch table
        b_rows = await db.fetch("""
            SELECT batch_id, group_id FROM batch 
            WHERE batch_id = $1 OR batch_id = $2
        """, inp, norm)
        
        if b_rows:
            for r in b_rows:
                resolved_batches.add(r['batch_id'])
                if r['group_id']:
                    resolved_groups.add(r['group_id'])
            continue
            
        # Check if it's a lecture group (e.g. 1A1, 2C1, 3C1, 1X1)
        g_rows = await db.fetch("""
            SELECT group_id FROM lecture_group 
            WHERE group_id = $1 OR group_id = $2
        """, inp, norm)
        
        if g_rows:
            for r in g_rows:
                resolved_groups.add(r['group_id'])
                # Also include all its child batches
                cb = await db.fetch("SELECT batch_id FROM batch WHERE group_id = $1", r['group_id'])
                for b in cb:
                    resolved_batches.add(b['batch_id'])
            continue

        # Check if it's a faculty code (in instructor table)
        f_rows = await db.fetch("""
            SELECT faculty_code FROM instructor 
            WHERE UPPER(faculty_code) = $1 OR UPPER(faculty_code) = $2
        """, inp, norm)
        if f_rows:
            resolved_faculties.add(f_rows[0]['faculty_code'].upper())
            continue

        # Check if it appears directly in timetable (group_id, batch_id, or faculty_code)
        t_rows = await db.fetch("""
            SELECT DISTINCT batch_id, group_id, faculty_code FROM timetable 
            WHERE batch_id = $1 OR batch_id = $2 
               OR group_id = $1 OR group_id = $2
               OR UPPER(faculty_code) = $1 OR UPPER(faculty_code) = $2
        """, inp, norm)
        
        if t_rows:
            for r in t_rows:
                if r['batch_id'] and (r['batch_id'].upper() == inp or r['batch_id'].upper() == norm):
                    resolved_batches.add(r['batch_id'])
                if r['group_id'] and (r['group_id'].upper() == inp or r['group_id'].upper() == norm):
                    resolved_groups.add(r['group_id'])
                if r['faculty_code'] and (r['faculty_code'].upper() == inp or r['faculty_code'].upper() == norm):
                    resolved_faculties.add(r['faculty_code'].upper())
            continue
            
        unresolved_inputs.append(inp)

    # If any input could not be identified, give a friendly clear error message
    if unresolved_inputs:
        raise HTTPException(
            status_code=404,
            detail=f"Could not find schedule for: {', '.join(unresolved_inputs)}. Please check the batch code (e.g. 1A11, 2C11), lecture group (e.g. 1A1, 2C1), or faculty code (e.g. ABP)."
        )

    # If include_faculty is requested, also add all faculty who teach the resolved batches/groups
    if include_faculty and (resolved_batches or resolved_groups):
        fac_records = await db.fetch("""
            SELECT DISTINCT faculty_code FROM timetable
            WHERE ((batch_id = ANY($1) AND batch_id IS NOT NULL)
               OR (group_id = ANY($2) AND group_id IS NOT NULL))
              AND faculty_code IS NOT NULL
        """, list(resolved_batches), list(resolved_groups))
        for fr in fac_records:
            if fr['faculty_code']:
                resolved_faculties.add(fr['faculty_code'].upper())

    # Query occupied slots for all resolved batches, groups, and faculty schedules
    # Note: A batch is occupied during its batch practicals/tutorials OR its group lectures.
    # Any faculty classes (catalog or manually added) also occupy their respective slots.
    occupied_records = await db.fetch("""
        SELECT day_of_week, slot_no, session_type, classroom_id, faculty_code
        FROM timetable
        WHERE (batch_id = ANY($1) AND batch_id IS NOT NULL)
           OR (group_id = ANY($2) AND group_id IS NOT NULL AND session_type = 'L')
           OR (faculty_code = ANY($3) AND faculty_code IS NOT NULL)
    """, list(resolved_batches), list(resolved_groups), list(resolved_faculties))
    
    occupied = set()
    for r in occupied_records:
        day = r['day_of_week'].upper()
        s_no = r['slot_no']
        occupied.add((day, s_no))
        is_lab = r['session_type'] == 'P' or (r['classroom_id'] and bool(re.match(r'^L\d{3}$', r['classroom_id'])))
        if is_lab:
            occupied.add((day, s_no + 1))
    
    has_saturday = any(r['day_of_week'].upper() == 'SATURDAY' for r in occupied_records)
    days = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY"]
    if has_saturday:
        days.append("SATURDAY")
    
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
        12: ("17:10:00", "18:00:00"),
        13: ("18:00:00", "18:50:00"),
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

SLOT_TIMES = {
    1: (time(8, 0), time(8, 50)),
    2: (time(8, 50), time(9, 40)),
    3: (time(9, 40), time(10, 30)),
    4: (time(10, 30), time(11, 20)),
    5: (time(11, 20), time(12, 10)),
    6: (time(12, 10), time(13, 0)),
    7: (time(13, 0), time(13, 50)),
    8: (time(13, 50), time(14, 40)),
    9: (time(14, 40), time(15, 30)),
    10: (time(15, 30), time(16, 20)),
    11: (time(16, 20), time(17, 10)),
    12: (time(17, 10), time(18, 0)),
    13: (time(18, 0), time(18, 50)),
    14: (time(18, 50), time(19, 40)),
}

ALLOWED_BOOKING_BLOCKS = [
    'B-Block', 'C-Block', 'D-Block', 'E-Block', 'F-Block', 'G-Block',
    'L-Block', 'CSED-Block', 'LP-Block', 'LT-Block', 'T-Block'
]

@app.get("/rooms/free", response_model=list[schemas.FreeRoom])
async def get_free_rooms(
    day: str,
    slot: int,
    date: Optional[str] = Query(None, description="Booking date YYYY-MM-DD"),
    block: Optional[str] = Query(None, description="Optional block filter")
):
    try:
        slot_start, slot_end = SLOT_TIMES.get(slot, (time(8, 0), time(8, 50)))

        # Determine target blocks: either user's specific block (if allowed) or all allowed blocks
        if block and block.strip():
            matched = [b for b in ALLOWED_BOOKING_BLOCKS if b.upper() == block.strip().upper()]
            target_blocks = matched if matched else [block.strip()]
        else:
            target_blocks = ALLOWED_BOOKING_BLOCKS

        if date and date.strip():
            from datetime import datetime
            try:
                date_val = datetime.strptime(date.strip(), "%Y-%m-%d").date()
            except ValueError:
                date_val = None

            if date_val:
                query = """
                    SELECT classroom_id, capacity, block 
                    FROM classroom 
                    WHERE block = ANY($1)
                    AND classroom_id NOT IN (
                        SELECT classroom_id FROM timetable 
                        WHERE UPPER(day_of_week) = $2 AND classroom_id IS NOT NULL AND (
                            slot_no = $3 OR 
                            (slot_no = $4 AND (session_type = 'P' OR classroom_id ~ '^L[0-9]{3}$'))
                        )
                    )
                    AND classroom_id NOT IN (
                        SELECT classroom_id FROM booking_request 
                        WHERE booking_date = $5
                          AND status <> 'REJECTED'
                          AND NOT (end_time <= $6 OR start_time >= $7)
                    )
                    ORDER BY block, classroom_id
                """
                records = await db.fetch(query, target_blocks, day.upper(), slot, slot - 1, date_val, slot_start, slot_end)
                return [dict(r) for r in records]

        query = """
            SELECT classroom_id, capacity, block 
            FROM classroom 
            WHERE block = ANY($1)
            AND classroom_id NOT IN (
                SELECT classroom_id FROM timetable 
                WHERE UPPER(day_of_week) = $2 AND classroom_id IS NOT NULL AND (
                    slot_no = $3 OR 
                    (slot_no = $4 AND (session_type = 'P' OR classroom_id ~ '^L[0-9]{3}$'))
                )
            )
            ORDER BY block, classroom_id
        """
        records = await db.fetch(query, target_blocks, day.upper(), slot, slot - 1)
        return [dict(r) for r in records]
    except Exception as e:
        import traceback
        traceback.print_exc()
        raise HTTPException(status_code=500, detail=str(e))

@app.get("/faculty", response_model=list[schemas.InstructorItem])
async def get_all_faculty():
    query = """
        SELECT faculty_code, full_name, role, department 
        FROM instructor
        WHERE faculty_code IS NOT NULL
        ORDER BY faculty_code;
    """
    records = await db.fetch(query)
    return [dict(r) for r in records]

@app.post("/faculty/class", response_model=schemas.FacultyAddClassResponse)
async def add_faculty_class(req: schemas.FacultyAddClassRequest):
    fac_code = req.faculty_code.strip().upper()
    if not fac_code:
        raise HTTPException(status_code=400, detail="Faculty code is required")
        
    day = req.day_of_week.strip().upper()
    valid_days = ['MONDAY', 'TUESDAY', 'WEDNESDAY', 'THURSDAY', 'FRIDAY', 'SATURDAY']
    if day not in valid_days:
        raise HTTPException(status_code=400, detail=f"Invalid day '{day}'. Must be one of {valid_days}")
        
    slot = int(req.slot_no)
    if slot < 1 or slot > 14:
        raise HTTPException(status_code=400, detail="Slot number must be between 1 and 14")
        
    st, et = SLOT_TIMES.get(slot, (time(8, 0), time(8, 50)))
    
    stype = req.session_type.strip().upper()
    if stype not in ['L', 'T', 'P']:
        stype = 'L'
        
    if stype == 'P':
        et = SLOT_TIMES.get(slot + 1, (None, et))[1]
        
    course_id = req.course_id.strip().upper()[:6]
    if not course_id:
        raise HTTPException(status_code=400, detail="Course code is required")
    course_name = (req.course_name or course_id).strip()
    
    classroom_id = req.classroom_id.strip().upper() if req.classroom_id else None
    bg = (req.batch_or_group or '').strip().upper()
    
    # 1. Ensure instructor exists
    inst = await db.fetchrow("SELECT faculty_code FROM instructor WHERE UPPER(faculty_code) = $1", fac_code)
    if not inst:
        await db.execute("""
            INSERT INTO instructor (faculty_code, full_name, role, department)
            VALUES ($1, $1, 'STANDARD_FACULTY', 'Faculty')
            ON CONFLICT (faculty_code) DO NOTHING;
        """, fac_code)
        
    # 2. Ensure course exists
    await db.execute("""
        INSERT INTO course (course_id, course_name)
        VALUES ($1, $2)
        ON CONFLICT (course_id) DO UPDATE SET course_name = COALESCE(EXCLUDED.course_name, course.course_name);
    """, course_id, course_name)
    
    # 3. Ensure classroom exists if provided & check conflict
    if classroom_id:
        m = re.match(r'^([A-Z]+)', classroom_id)
        blk = (m.group(1).upper() + "-Block") if m else "Main"
        await db.execute("""
            INSERT INTO classroom (classroom_id, capacity, block)
            VALUES ($1, 60, $2)
            ON CONFLICT (classroom_id) DO NOTHING;
        """, classroom_id, blk)
        
        conflict = await db.fetchrow("""
            SELECT t.course_id, t.faculty_code, i.full_name
            FROM timetable t
            LEFT JOIN instructor i ON t.faculty_code = i.faculty_code
            WHERE UPPER(t.classroom_id) = $1 AND t.day_of_week = $2 AND t.slot_no = $3
        """, classroom_id, day, slot)
        if conflict:
            c_name = conflict['full_name'] or conflict['faculty_code'] or 'another instructor'
            raise HTTPException(
                status_code=400,
                detail=f"Room {classroom_id} is already occupied on {day} slot {slot} by {conflict['course_id']} ({c_name})."
            )
            
    # 4. Determine group_id and batch_id satisfying chk_level
    if stype == 'L':
        gid = bg if bg else '1A1'
        await db.execute("""
            INSERT INTO lecture_group (group_id, year, branch)
            VALUES ($1, 1, 'OTHER')
            ON CONFLICT (group_id) DO NOTHING;
        """, gid)
        bid = None
    else:
        bid = bg if bg else '1A1A'
        gid = bid[:3] if len(bid) >= 3 else '1A1'
        await db.execute("""
            INSERT INTO lecture_group (group_id, year, branch)
            VALUES ($1, 1, 'OTHER')
            ON CONFLICT (group_id) DO NOTHING;
        """, gid)
        await db.execute("""
            INSERT INTO batch (batch_id, group_id, section, year, branch)
            VALUES ($1, $2, 'A', 1, 'OTHER')
            ON CONFLICT (batch_id) DO NOTHING;
        """, bid, gid)
        gid = None
        
    # 5. Insert into timetable
    timetable_id = await db.fetchval("""
        INSERT INTO timetable (
            group_id, batch_id, classroom_id, course_id, session_type, faculty_code, day_of_week, slot_no, start_time, end_time, status
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
        RETURNING timetable_id;
    """, gid, bid, classroom_id, course_id, stype, fac_code, day, slot, st, et, req.status)
    
    rec = await db.fetchrow("SELECT * FROM v_timetable_full WHERE timetable_id = $1", timetable_id)
    
    return {
        "success": True,
        "message": f"Class successfully scheduled for {fac_code} on {day} slot {slot}.",
        "timetable_id": timetable_id,
        "faculty_class": dict(rec)
    }

@app.delete("/faculty/class/{timetable_id}")
async def delete_faculty_class(timetable_id: int):
    res = await db.execute("DELETE FROM timetable WHERE timetable_id = $1", timetable_id)
    if res == "DELETE 0":
        raise HTTPException(status_code=404, detail="Class not found or already deleted")
    return {"success": True, "message": "Class removed from schedule"}

@app.get("/faculty/{faculty_code}", response_model=list[schemas.FacultyClass])
async def get_faculty_classes(faculty_code: str):
    query = """
        SELECT * FROM v_timetable_full
        WHERE UPPER(faculty_code) = UPPER($1)
        ORDER BY 
            CASE day_of_week 
                WHEN 'MONDAY' THEN 1 
                WHEN 'TUESDAY' THEN 2 
                WHEN 'WEDNESDAY' THEN 3 
                WHEN 'THURSDAY' THEN 4 
                WHEN 'FRIDAY' THEN 5 
                ELSE 6 
            END,
            start_time
    """
    records = await db.fetch(query, faculty_code.strip())
    result = []
    for r in records:
        entry = dict(r)
        # Ensure practical duration spans 2 slots
        if entry.get('session_type') == 'P' and entry.get('slot_no'):
            next_slot = entry['slot_no'] + 1
            if next_slot in SLOT_TIMES:
                entry['end_time'] = SLOT_TIMES[next_slot][1]
        result.append(entry)
    return result

@app.get("/room/{classroom_id}/schedule", response_model=list[schemas.RoomScheduleEntry])
async def get_room_schedule(classroom_id: str):
    query = """
        SELECT * FROM v_timetable_full
        WHERE UPPER(classroom_id) = UPPER($1)
        ORDER BY 
            CASE day_of_week 
                WHEN 'MONDAY' THEN 1 
                WHEN 'TUESDAY' THEN 2 
                WHEN 'WEDNESDAY' THEN 3 
                WHEN 'THURSDAY' THEN 4 
                WHEN 'FRIDAY' THEN 5 
                ELSE 6 
            END,
            start_time
    """
    records = await db.fetch(query, classroom_id.strip())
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
