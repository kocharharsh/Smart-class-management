import asyncio
import asyncpg
import openpyxl
import re
import os
from datetime import time
from dotenv import load_dotenv

load_dotenv("d:/backend/Class manager/backend/.env")
db_url = os.getenv("DATABASE_URL")

fpath = r"d:\backend\Class manager\Timetables\Combined_Timetable_July_to_Dec_2026.xlsx"

fake_rooms = {
    'ABD', 'ALU', 'AMR', 'AMT', 'DAS', 'DPS', 'HSC', 'ISD', 'MJS', 'MNP', 'MOM', 
    'PPS', 'PUL', 'RKR', 'RKU', 'SAK', 'SBJ', 'SCS', 'SHG', 'SHR', '(---)', 'TBD'
}

def parse_time(val):
    if isinstance(val, time):
        return val
    if isinstance(val, str):
        parts = val.strip().split(':')
        return time(int(parts[0]), int(parts[1]), int(parts[2]) if len(parts) > 2 else 0)
    return time(8, 0)

async def main():
    print(f"Reading {fpath}...")
    wb = openpyxl.load_workbook(fpath, read_only=True, data_only=True)
    ws = wb["Master Combined"]
    rows = list(ws.iter_rows(values_only=True))
    wb.close()
    print(f"Loaded {len(rows)-1} rows from Master Combined.")

    groups = {}        # gid -> (gid, year, branch)
    batches = {}       # bid -> (bid, gid, sec, year, branch)
    courses = {}       # cid -> (cid, cname)
    instructors = {}   # fac_code -> (fac_code, fac_name, 'Faculty')
    classrooms = {}    # room_id -> (room_id, 60, block)
    timetable_records = []

    for r in rows[1:]:
        year = int(r[0]) if r[0] else 1
        branch = str(r[1]).strip() if r[1] else "OTHER"
        gid = str(r[2]).strip().upper() if r[2] else None
        bid = str(r[3]).strip().upper() if r[3] else None
        day = str(r[4]).strip().upper() if r[4] else "MONDAY"
        slot_no = int(r[5]) if r[5] else 1
        
        st = parse_time(r[6])
        et = parse_time(r[7])
        
        cid = str(r[8]).strip()[:6] if r[8] else "UNKNOWN"
        cname = str(r[9]).strip() if r[9] else ""
        stype_raw = str(r[10]).strip().upper() if r[10] else "LECTURE"
        if "LEC" in stype_raw or stype_raw == "L":
            stype = "L"
        elif "TUT" in stype_raw or stype_raw == "T":
            stype = "T"
        elif "PRAC" in stype_raw or stype_raw == "P" or "LAB" in stype_raw:
            stype = "P"
        else:
            stype = "L"
            
        rm_raw = str(r[11]).strip().upper() if r[11] is not None else None
        blk_raw = str(r[12]).strip() if r[12] is not None else None
        fac_code = str(r[13]).strip()[:10] if r[13] is not None else None
        fac_name = str(r[14]).strip() if r[14] is not None else fac_code
        
        # Room cleaning
        room_id = rm_raw
        if room_id in fake_rooms:
            if room_id not in ['(---)', 'TBD'] and not fac_code:
                fac_code = room_id
                fac_name = room_id
            room_id = None
            
        if room_id:
            if not blk_raw or blk_raw == "Main":
                m = re.match(r'^([A-Z]+)', room_id)
                blk = (m.group(1).upper() + "-Block") if m else "Main"
            else:
                blk = blk_raw
            if room_id not in classrooms:
                classrooms[room_id] = (room_id, 60, blk)
                
        if cid and cid not in courses:
            courses[cid] = (cid, cname)
        if fac_code and fac_code not in instructors:
            instructors[fac_code] = (fac_code, fac_name, "Faculty")
        if gid and gid not in groups:
            groups[gid] = (gid, year, branch)
            
        if stype == "L":
            timetable_records.append((
                gid, None, room_id, cid, "L", fac_code, day, slot_no, st, et
            ))
        else:
            effective_bid = bid if (bid and bid != "ALL") else f"{gid}A"
            if effective_bid not in batches:
                sec = effective_bid[-1] if effective_bid else "A"
                batches[effective_bid] = (effective_bid, gid, sec, year, branch)
            timetable_records.append((
                None, effective_bid, room_id, cid, stype, fac_code, day, slot_no, st, et
            ))

    print(f"Connecting to database {db_url}...")
    conn = await asyncpg.connect(db_url)
    
    # Also load all catalog classrooms so every room in campus is known
    catalog_path = r"d:\backend\Class manager\Timetables\Campus_Classrooms_Master_Catalog.xlsx"
    if os.path.exists(catalog_path):
        cwb = openpyxl.load_workbook(catalog_path, read_only=True, data_only=True)
        for sname in cwb.sheetnames:
            if sname == "Campus Blocks Summary": continue
            cws = cwb[sname]
            for crow in cws.iter_rows(values_only=True):
                crm = crow[0]
                cblk = crow[1]
                ccap = crow[2]
                if crm and str(crm).strip() not in ["Room ID", "None", "(---)", "TBD"] and not str(crm).startswith("(") and "INVENTORY" not in str(crm) and "SUMMARY" not in str(crm) and len(str(crm).strip()) <= 20:
                    crm_str = str(crm).strip().upper()
                    if crm_str not in classrooms and crm_str not in fake_rooms:
                        classrooms[crm_str] = (crm_str, int(ccap) if ccap else 60, str(cblk).strip() if cblk else "Main")
        cwb.close()
    
    print("Disabling trigger trg_room_double_book...")
    await conn.execute("ALTER TABLE timetable DISABLE TRIGGER trg_room_double_book;")
    
    print("Clearing timetable table...")
    await conn.execute("TRUNCATE TABLE timetable RESTART IDENTITY;")
    
    print(f"Inserting {len(groups)} lecture groups...")
    await conn.executemany("""
        INSERT INTO lecture_group (group_id, year, branch)
        VALUES ($1, $2, $3)
        ON CONFLICT (group_id) DO NOTHING;
    """, list(groups.values()))

    print(f"Inserting {len(batches)} batches...")
    await conn.executemany("""
        INSERT INTO batch (batch_id, group_id, section, year, branch)
        VALUES ($1, $2, $3, $4, $5)
        ON CONFLICT (batch_id) DO NOTHING;
    """, list(batches.values()))

    print(f"Inserting {len(courses)} courses...")
    await conn.executemany("""
        INSERT INTO course (course_id, course_name)
        VALUES ($1, $2)
        ON CONFLICT (course_id) DO UPDATE SET course_name = EXCLUDED.course_name;
    """, list(courses.values()))

    print(f"Inserting {len(instructors)} instructors...")
    await conn.executemany("""
        INSERT INTO instructor (faculty_code, full_name, department)
        VALUES ($1, $2, $3)
        ON CONFLICT (faculty_code) DO NOTHING;
    """, list(instructors.values()))

    print(f"Inserting {len(classrooms)} classrooms...")
    await conn.executemany("""
        INSERT INTO classroom (classroom_id, capacity, block)
        VALUES ($1, $2, $3)
        ON CONFLICT (classroom_id) DO UPDATE SET block = EXCLUDED.block;
    """, list(classrooms.values()))

    # Delete any fake rooms from classroom
    await conn.execute("""
        DELETE FROM classroom WHERE classroom_id IN (
            'ABD', 'ALU', 'AMR', 'AMT', 'DAS', 'DPS', 'HSC', 'ISD', 'MJS', 'MNP', 'MOM', 
            'PPS', 'PUL', 'RKR', 'RKU', 'SAK', 'SBJ', 'SCS', 'SHG', 'SHR', '(---)', 'TBD'
        );
    """)

    print(f"Inserting {len(timetable_records)} timetable records from Master Combined...")
    await conn.executemany("""
        INSERT INTO timetable (
            group_id, batch_id, classroom_id, course_id, session_type, faculty_code, day_of_week, slot_no, start_time, end_time
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
    """, timetable_records)

    print("Re-enabling trigger trg_room_double_book...")
    await conn.execute("ALTER TABLE timetable ENABLE TRIGGER trg_room_double_book;")

    total_inserted = await conn.fetchval("SELECT COUNT(*) FROM timetable;")
    total_classrooms = await conn.fetchval("SELECT COUNT(*) FROM classroom;")
    occupied_classrooms = await conn.fetchval("SELECT COUNT(DISTINCT classroom_id) FROM timetable WHERE classroom_id IS NOT NULL;")

    print(f"\n================ IMPORT COMPLETE ================")
    print(f"Total timetable records: {total_inserted}")
    print(f"Total campus classrooms: {total_classrooms}")
    print(f"Distinct classrooms linked in timetable: {occupied_classrooms}")
    
    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
