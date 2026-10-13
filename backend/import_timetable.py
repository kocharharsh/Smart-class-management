import asyncio
import os
import re
from datetime import time
import openpyxl
import asyncpg
from dotenv import load_dotenv

# Load database configuration
load_dotenv(os.path.join(os.path.dirname(__file__), ".env"))
DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://postgres:harsh246@localhost:5432/Class_management")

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

DAYS = ["MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]

SHEETS_META = [
    {"name": "FIRST YEAR A ", "year": 1, "sec": "A", "branch": "FY",  "lec_r": 4, "tut_r": 5, "prac_r": 6, "start_c": 5, "slot1_rows": [8, 36, 64, 92, 120, 148]},
    {"name": "FIRST YEAR B",  "year": 1, "sec": "B", "branch": "FY",  "lec_r": 5, "tut_r": 6, "prac_r": 7, "start_c": 5, "slot1_rows": [9, 37, 65, 93, 121, 149]},
    {"name": "2ND YEAR A ",  "year": 2, "sec": "A", "branch": "EIC", "lec_r": 4, "tut_r": 5, "prac_r": 6, "start_c": 5, "slot1_rows": [8, 36, 64, 92, 120, 148]},
    {"name": "2ND YEARB B",  "year": 2, "sec": "B", "branch": "COE", "lec_r": 4, "tut_r": 5, "prac_r": 6, "start_c": 5, "slot1_rows": [8, 36, 64, 92, 120, 148]},
    {"name": "3RD YEAR A",   "year": 3, "sec": "A", "branch": "EIC", "lec_r": 4, "tut_r": 5, "prac_r": 6, "start_c": 6, "slot1_rows": [8, 36, 64, 92, 120, 148]},
    {"name": "3RD YEAR B",   "year": 3, "sec": "B", "branch": "COE", "lec_r": 4, "tut_r": 5, "prac_r": 6, "start_c": 5, "slot1_rows": [7, 35, 63, 91, 119, 147]},
    {"name": "4TH YEAR A",   "year": 4, "sec": "A", "branch": "EIC", "lec_r": 5, "tut_r": 6, "prac_r": 7, "start_c": 5, "slot1_rows": [8, 36, 64, 92, 120, 148]},
    {"name": "4TH YEAR B",   "year": 4, "sec": "B", "branch": "COE", "lec_r": 5, "tut_r": 6, "prac_r": 7, "start_c": 5, "slot1_rows": [8, 36, 64, 92, 120, 148]},
]

BRANCH_MAP = {
    "C": "COE",
    "D": "ELE",
    "E": "EIC",
    "F": "ECE",
    "G": "BT",
    "H": "MEE",
    "I": "MEC",
    "J": "BME",
    "O": "ENC",
    "P": "COPC",
    "Q": "COPC",
    "R": "COBS",
    "S": "EEC",
    "U": "CCA",
    "V": "EVD",
    "W": "MEC",
    "X": "COSE",
}

def get_branch(group_id: str, year: int) -> str:
    gid = group_id.upper().strip()
    if gid == "LEET":
        return "COPC"
    m = re.match(r"^(\d)([A-Z])", gid)
    if not m:
        return "OTHER"
    y = int(m.group(1))
    letter = m.group(2)
    if y == 1:
        if letter == "A":
            return "GROUP A"
        elif letter == "B":
            return "GROUP B"
        else:
            return BRANCH_MAP.get(letter, "OTHER")
    else:
        if letter == "A":
            return "CHE"
        elif letter == "B":
            return "CIE"
        else:
            return BRANCH_MAP.get(letter, "OTHER")

def derive_block(room_id: str) -> str:
    m = re.match(r"^([A-Za-z]+)", room_id)
    return (m.group(1).upper() + "-Block") if m else "Main"

async def run_import():
    excel_path = os.path.join(os.path.dirname(__file__), "..", "Timetables", "TIME TABLE JULYTODEC2026.xlsx")
    print(f"Loading Excel workbook: {excel_path} ...")
    wb = openpyxl.load_workbook(excel_path, data_only=True)
    
    lecture_groups_map = {} # group_id -> (group_id, year, branch)
    batches_map = {}        # batch_id -> (batch_id, group_id, section, year, branch)
    courses_set = set()     # course_id
    rooms_set = set()       # classroom_id
    faculty_set = set()     # faculty_code
    timetable_records = []  # list of tuples

    print("Extracting sheets...")
    for meta in SHEETS_META:
        sheet_name = meta["name"]
        year = meta["year"]
        section = meta["sec"]
        default_branch = meta["branch"]
        ws = wb[sheet_name]
        
        # 1. Parse header row for groups and batches
        col_mappings = [] # (col_idx, group_id, tut_id, batch_id)
        current_gid = None
        
        for c in range(meta["start_c"], ws.max_column + 1):
            g_cell = ws.cell(meta["lec_r"], c).value
            t_cell = ws.cell(meta["tut_r"], c).value
            p_cell = ws.cell(meta["prac_r"], c).value
            
            if g_cell:
                g_str = str(g_cell).strip().upper()
                if g_str not in ["LECTURE", "TUTORIAL", "PRACTICAL", "DAY", "HOURS"]:
                    current_gid = g_str[:4]
                    if current_gid not in lecture_groups_map:
                        branch_name = get_branch(current_gid, year)
                        lecture_groups_map[current_gid] = (current_gid, year, branch_name)
                        
            if p_cell:
                p_str = str(p_cell).strip().upper()
                if p_str not in ["LECTURE", "TUTORIAL", "PRACTICAL", "DAY", "HOURS", "SR NO", "SR.NO"]:
                    bid = p_str[:6]
                    tid = str(t_cell).strip().upper()[:6] if t_cell else None
                    if current_gid:
                        col_mappings.append((c, current_gid, tid, bid))
                        if bid not in batches_map:
                            branch_name = get_branch(current_gid, year)
                            batches_map[bid] = (bid, current_gid, section, year, branch_name)

        # 2. Parse slots across days
        for day_idx, base_row in enumerate(meta["slot1_rows"]):
            day = DAYS[day_idx]
            for slot_no in range(1, 15):
                r_top = base_row + (slot_no - 1) * 2
                r_bot = r_top + 1
                start_t, end_t = SLOT_TIMES[slot_no]
                
                seen_lectures_in_slot = set()
                
                for col_idx, gid, tid, bid in col_mappings:
                    top_val = ws.cell(r_top, col_idx).value
                    if not top_val:
                        continue
                    v_str = str(top_val).strip()
                    if not v_str or v_str.upper() in ["DAY", "HOURS", "SR NO", "SR.NO", "LAB"]:
                        continue
                        
                    # Parse course code and session type
                    s_clean = re.sub(r"\s+", "", v_str).upper()
                    m = re.match(r"^([A-Z0-9\-_]+?)([LTP])$", s_clean)
                    if m:
                        cid = m.group(1)[:6]
                        stype = m.group(2)
                    else:
                        cid = s_clean[:6]
                        stype = "L"
                        
                    # Parse room
                    room_val = ws.cell(r_bot, col_idx).value
                    room_str = str(room_val).strip() if room_val else "TBD"
                    room_str = room_str[:20]
                    
                    # Parse faculty
                    fac_val = ws.cell(r_bot, col_idx + 1).value
                    fac_str = str(fac_val).strip() if fac_val else None
                    if stype == "P":
                        p_fac = ws.cell(r_top + 3, col_idx).value
                        if p_fac and not fac_str:
                            fac_str = str(p_fac).strip()
                    fac_str = fac_str[:10] if fac_str else None
                    
                    courses_set.add(cid)
                    rooms_set.add(room_str)
                    if fac_str:
                        faculty_set.add(fac_str)
                        
                    if stype == "L":
                        # Lecture: only 1 entry per group per slot
                        if (gid, slot_no, day) not in seen_lectures_in_slot:
                            seen_lectures_in_slot.add((gid, slot_no, day))
                            timetable_records.append((
                                gid, None, room_str, cid, "L", fac_str, day, slot_no, start_t, end_t
                            ))
                    else:
                        # Tutorial or Practical: assigned to specific batch
                        timetable_records.append((
                            None, bid, room_str, cid, stype, fac_str, day, slot_no, start_t, end_t
                        ))
                        
        print(f" -> Processed {sheet_name}: total timetable records so far = {len(timetable_records)}")

    wb.close()
    
    # 3. Insert into Database
    print("\nConnecting to PostgreSQL...")
    conn = await asyncpg.connect(DATABASE_URL)
    
    print("Clearing tables and resetting sequences...")
    await conn.execute("""
        TRUNCATE TABLE 
            timetable,
            booking_batch,
            booking_request,
            batch,
            lecture_group,
            course,
            instructor,
            classroom
        RESTART IDENTITY CASCADE;
    """)
    
    # Temporarily disable room double booking trigger for bulk ingestion
    await conn.execute("ALTER TABLE timetable DISABLE TRIGGER trg_room_double_book;")
    
    print(f"Inserting {len(lecture_groups_map)} lecture groups...")
    lg_values = list(lecture_groups_map.values())
    await conn.executemany("""
        INSERT INTO lecture_group (group_id, year, branch)
        VALUES ($1, $2, $3)
        ON CONFLICT (group_id) DO NOTHING;
    """, lg_values)
    
    print(f"Inserting {len(batches_map)} batches...")
    b_values = list(batches_map.values())
    await conn.executemany("""
        INSERT INTO batch (batch_id, group_id, section, year, branch)
        VALUES ($1, $2, $3, $4, $5)
        ON CONFLICT (batch_id) DO NOTHING;
    """, b_values)
    
    print(f"Inserting {len(courses_set)} courses...")
    c_values = [(c, c, "Academic") for c in courses_set]
    await conn.executemany("""
        INSERT INTO course (course_id, course_name, department)
        VALUES ($1, $2, $3)
        ON CONFLICT (course_id) DO NOTHING;
    """, c_values)
    
    print(f"Inserting {len(rooms_set)} classrooms...")
    r_values = [(r, 60, derive_block(r)) for r in rooms_set]
    await conn.executemany("""
        INSERT INTO classroom (classroom_id, capacity, block)
        VALUES ($1, $2, $3)
        ON CONFLICT (classroom_id) DO NOTHING;
    """, r_values)
    
    print(f"Inserting {len(faculty_set)} instructors...")
    f_values = [(f, f, "Faculty") for f in faculty_set]
    await conn.executemany("""
        INSERT INTO instructor (faculty_code, full_name, department)
        VALUES ($1, $2, $3)
        ON CONFLICT (faculty_code) DO NOTHING;
    """, f_values)
    
    print(f"Inserting {len(timetable_records)} timetable rows...")
    await conn.executemany("""
        INSERT INTO timetable (
            group_id, batch_id, classroom_id, course_id, 
            session_type, faculty_code, day_of_week, slot_no, 
            start_time, end_time
        )
        VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
    """, timetable_records)
    
    # Re-enable trigger
    await conn.execute("ALTER TABLE timetable ENABLE TRIGGER trg_room_double_book;")
    
    # Verification
    print("\n--- INGESTION COMPLETE: DATABASE COUNTS ---")
    for tbl in ["lecture_group", "batch", "course", "classroom", "instructor", "timetable"]:
        count = await conn.fetchval(f"SELECT COUNT(*) FROM {tbl};")
        print(f" - {tbl:15s}: {count} rows")
        
    await conn.close()

if __name__ == "__main__":
    asyncio.run(run_import())
