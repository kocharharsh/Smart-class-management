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

def classify_token(token):
    if not token:
        return ("NONE", None)
    t = str(token).strip()
    t = re.sub(r"^[/\s\-_]+|[/\s\-_\?]+$", "", t)
    if not t:
        return ("NONE", None)
    
    tu = t.upper()
    if tu in ["(---)", "TBD", "NONE", "NIL", "-", "UNKNOWN"]:
        return ("NONE", None)
    if tu in ["FIRST WEEK", "1ST WEEK"]:
        return ("STATUS_FIRST_WEEK", None)
    if tu in ["SECOND WEEK", "SECOND WEE", "2ND WEEK"]:
        return ("STATUS_SECOND_WEEK", None)
    if tu in ["ALTERNATE", "ALT"]:
        return ("STATUS_ALTERNATE", None)
    if re.match(r"^[A-Z]\d{3}$", tu) or "LAB" in tu:
        return ("ROOM_ARTIFACT", t)
    
    # Excluded categories
    if re.match(r"^LC-?\d+$", tu):
        return ("EXCLUDED_LC", None)
    if re.match(r"^APC-?\d+$", tu):
        return ("EXCLUDED_APC", None)
    if re.match(r"^RF-?\d+$", tu) or tu.endswith("-RF") or tu.endswith("-JF") or re.match(r"^RSF-?\d+$", tu):
        return ("EXCLUDED_RF", None)
    if re.match(r"^(NF|PF|NT)-?\d*$", tu):
        return ("EXCLUDED_PLACEHOLDER", None)
    if tu == "T14":
        return ("EXCLUDED_OTHER", None)
        
    # Valid Categories
    if re.match(r"^TA\d+$", tu):
        return ("TEACHING_ASSISTANT", tu)
    if tu.endswith("-RA") or tu.endswith("-CRA") or tu.endswith("-R") or re.match(r"^RA\d*$", tu) or tu == "KRT-TA":
        return ("RESEARCH_ASSOCIATE", tu)
    if re.match(r"^[A-Z]+\s+[A-Z]+", tu):
        return ("FULL_NAME", tu)
    if re.match(r"^[A-Z0-9]{2,5}(-[0-9]+)?$", tu):
        return ("STANDARD_FACULTY", tu)
        
    return ("STANDARD_FACULTY", tu)

def parse_time(val):
    if isinstance(val, time):
        return val
    if isinstance(val, str):
        parts = val.strip().split(':')
        return time(int(parts[0]), int(parts[1]), int(parts[2]) if len(parts) > 2 else 0)
    return time(8, 0)

async def migrate_and_reload():
    print(f"Connecting to database {db_url}...")
    conn = await asyncpg.connect(db_url)
    
    print("1. Updating schema and column lengths...")
    # Drop view first because it depends on timetable columns
    await conn.execute("DROP VIEW IF EXISTS v_timetable_full CASCADE;")
    await conn.execute("DROP VIEW IF EXISTS v_room_occupancy CASCADE;")
    
    # Drop conflicting unique indexes on timetable
    await conn.execute("DROP INDEX IF EXISTS uniq_batch_slot CASCADE;")
    await conn.execute("DROP INDEX IF EXISTS idx_timetable_tp_unique CASCADE;")
    await conn.execute("DROP INDEX IF EXISTS uniq_batch_slot_room CASCADE;")
    await conn.execute("DROP INDEX IF EXISTS uniq_group_slot_room CASCADE;")
    await conn.execute("DROP INDEX IF EXISTS uniq_batch_slot_room_status CASCADE;")
    
    # Alter column lengths
    await conn.execute("ALTER TABLE instructor ALTER COLUMN faculty_code TYPE character varying(50);")
    await conn.execute("ALTER TABLE timetable ALTER COLUMN faculty_code TYPE character varying(50);")
    await conn.execute("ALTER TABLE timetable ALTER COLUMN classroom_id DROP NOT NULL;")
    await conn.execute("ALTER TABLE timetable ADD COLUMN IF NOT EXISTS status character varying(30);")
    
    # Also add role column to instructor if not exists
    await conn.execute("ALTER TABLE instructor ADD COLUMN IF NOT EXISTS role character varying(30);")
    
    print("2. Parsing excel data from Master Combined...")
    wb = openpyxl.load_workbook(fpath, read_only=True, data_only=True)
    ws = wb["Master Combined"]
    rows = list(ws.iter_rows(values_only=True))
    wb.close()
    print(f"Loaded {len(rows)-1} rows.")
    
    fake_rooms = {
        'ABD', 'ALU', 'AMR', 'AMT', 'DAS', 'DPS', 'HSC', 'ISD', 'MJS', 'MNP', 'MOM', 
        'PPS', 'PUL', 'RKR', 'RKU', 'SAK', 'SBJ', 'SCS', 'SHG', 'SHR', '(---)', 'TBD'
    }
    
    groups = {}        # gid -> (gid, year, branch)
    batches = {}       # bid -> (bid, gid, sec, year, branch)
    courses = {}       # cid -> (cid, cname)
    instructors = {}   # fac_code -> (fac_code, full_name, role, department)
    classrooms = {}    # room_id -> (room_id, capacity, block)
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
        cid_raw = str(r[8]).strip() if r[8] else "UNKNOWN"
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
            
        rm_raw = str(r[11]).strip().upper() if r[11] is not None else ""
        blk_raw = str(r[12]).strip() if r[12] is not None else None
        fac_raw = str(r[13]).strip() if r[13] is not None else ""
        fname_raw = str(r[14]).strip() if r[14] is not None else ""
        
        # Room cleaning
        if rm_raw in fake_rooms:
            if rm_raw not in ['(---)', 'TBD'] and not fac_raw:
                fac_raw = rm_raw
                fname_raw = rm_raw
            rm_raw = ""
            
        if gid and gid not in groups:
            groups[gid] = (gid, year, branch)
            
        # Check if fac_raw has slashes
        if "/" in fac_raw:
            fac_parts = [p.strip() for p in fac_raw.split("/") if p.strip()]
            room_parts = [p.strip() for p in rm_raw.split("/") if p.strip()] if "/" in rm_raw else [rm_raw, rm_raw]
            course_parts = [p.strip() for p in cid_raw.split("/") if p.strip()] if "/" in cid_raw else [cid_raw, cid_raw]
            
            # Check if more than 1 batch (Elective class)
            is_multi_batch = (bid == "ALL" or not bid or "," in str(bid))
            
            if is_multi_batch:
                # Elective class: faculty code corresponds to courses mentioned in slot with slashes
                for i, f_token in enumerate(fac_parts):
                    c_token = course_parts[i] if i < len(course_parts) else course_parts[-1]
                    r_token = room_parts[i] if i < len(room_parts) else room_parts[-1]
                    cat, valid_fcode = classify_token(f_token)
                    
                    if valid_fcode and valid_fcode not in instructors:
                        instructors[valid_fcode] = (valid_fcode, fname_raw if fname_raw and "/" not in fname_raw else valid_fcode, cat, "Faculty")
                    if c_token and c_token not in courses:
                        courses[c_token[:6]] = (c_token[:6], cname)
                    if r_token and r_token not in classrooms:
                        blk = (r_token[0].upper() + "-Block") if blk_raw in [None, "Main"] else blk_raw
                        classrooms[r_token] = (r_token, 60, blk)
                        
                    timetable_records.append((
                        gid, None, r_token if r_token else None, c_token[:6], stype, valid_fcode, day, slot_no, st, et, None
                    ))
            else:
                # Switching of labs within a semester: include BOTH in timetable
                effective_bid = bid if (bid and bid != "ALL") else f"{gid}A"
                if effective_bid not in batches:
                    sec = effective_bid[-1] if effective_bid else "A"
                    batches[effective_bid] = (effective_bid, gid, sec, year, branch)
                if cid_raw[:6] not in courses:
                    courses[cid_raw[:6]] = (cid_raw[:6], cname)
                    
                # Session 1
                f1_cat, f1_code = classify_token(fac_parts[0]) if len(fac_parts) > 0 else ("NONE", None)
                r1 = room_parts[0] if len(room_parts) > 0 and room_parts[0] else (rm_raw if rm_raw else None)
                if f1_code and f1_code not in instructors:
                    instructors[f1_code] = (f1_code, f1_code, f1_cat, "Faculty")
                if r1 and r1 not in classrooms:
                    blk = (r1[0].upper() + "-Block") if blk_raw in [None, "Main"] else blk_raw
                    classrooms[r1] = (r1, 60, blk)
                timetable_records.append((
                    None, effective_bid, r1, cid_raw[:6], stype, f1_code, day, slot_no, st, et, "First Week"
                ))
                
                # Session 2
                f2_cat, f2_code = classify_token(fac_parts[1]) if len(fac_parts) > 1 else ("NONE", None)
                r2 = room_parts[1] if len(room_parts) > 1 and room_parts[1] else (rm_raw if rm_raw else None)
                if f2_code and f2_code not in instructors:
                    instructors[f2_code] = (f2_code, f2_code, f2_cat, "Faculty")
                if r2 and r2 not in classrooms:
                    blk = (r2[0].upper() + "-Block") if blk_raw in [None, "Main"] else blk_raw
                    classrooms[r2] = (r2, 60, blk)
                timetable_records.append((
                    None, effective_bid, r2, cid_raw[:6], stype, f2_code, day, slot_no, st, et, "Second Week"
                ))
        else:
            # Single token or no slash
            cat, valid_fcode = classify_token(fac_raw)
            status = None
            rm_final = rm_raw if rm_raw and rm_raw not in ["(---)", "TBD"] else None
            
            if cat == "STATUS_FIRST_WEEK":
                status = "First Week"
            elif cat == "STATUS_SECOND_WEEK":
                status = "Second Week"
            elif cat == "STATUS_ALTERNATE":
                status = "Alternate Week"
            elif cat == "ROOM_ARTIFACT":
                rm_final = valid_fcode
                valid_fcode = None
                
            if valid_fcode and valid_fcode not in instructors:
                display_fname = fname_raw if fname_raw else valid_fcode
                instructors[valid_fcode] = (valid_fcode, display_fname, cat, "Faculty")
            if cid_raw[:6] not in courses:
                courses[cid_raw[:6]] = (cid_raw[:6], cname)
            if rm_final and rm_final not in classrooms:
                blk = (rm_final[0].upper() + "-Block") if blk_raw in [None, "Main"] else blk_raw
                classrooms[rm_final] = (rm_final, 60, blk)
                
            if stype == "L":
                timetable_records.append((
                    gid, None, rm_final, cid_raw[:6], "L", valid_fcode, day, slot_no, st, et, status
                ))
            else:
                effective_bid = bid if (bid and bid != "ALL") else f"{gid}A"
                if effective_bid not in batches:
                    sec = effective_bid[-1] if effective_bid else "A"
                    batches[effective_bid] = (effective_bid, gid, sec, year, branch)
                timetable_records.append((
                    None, effective_bid, rm_final, cid_raw[:6], stype, valid_fcode, day, slot_no, st, et, status
                ))
                
    # Also load catalog classrooms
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
        
    print("3. Disabling triggers and clearing timetable table...")
    await conn.execute("ALTER TABLE timetable DISABLE TRIGGER trg_room_double_book;")
    await conn.execute("TRUNCATE TABLE timetable RESTART IDENTITY CASCADE;")
    
    print(f"4. Inserting {len(groups)} lecture groups...")
    await conn.executemany("""
        INSERT INTO lecture_group (group_id, year, branch)
        VALUES ($1, $2, $3)
        ON CONFLICT (group_id) DO NOTHING;
    """, list(groups.values()))

    print(f"5. Inserting {len(batches)} batches...")
    await conn.executemany("""
        INSERT INTO batch (batch_id, group_id, section, year, branch)
        VALUES ($1, $2, $3, $4, $5)
        ON CONFLICT (batch_id) DO NOTHING;
    """, list(batches.values()))

    print(f"6. Inserting {len(courses)} courses...")
    await conn.executemany("""
        INSERT INTO course (course_id, course_name)
        VALUES ($1, $2)
        ON CONFLICT (course_id) DO UPDATE SET course_name = EXCLUDED.course_name;
    """, list(courses.values()))

    print(f"7. Inserting {len(classrooms)} classrooms...")
    await conn.executemany("""
        INSERT INTO classroom (classroom_id, capacity, block)
        VALUES ($1, $2, $3)
        ON CONFLICT (classroom_id) DO UPDATE SET block = EXCLUDED.block;
    """, list(classrooms.values()))

    print("8. Clearing old instructors and inserting newly tagged instructors...")
    await conn.execute("DELETE FROM booking_request;")
    await conn.execute("DELETE FROM instructor;")
    await conn.executemany("""
        INSERT INTO instructor (faculty_code, full_name, role, department)
        VALUES ($1, $2, $3, $4)
        ON CONFLICT (faculty_code) DO UPDATE SET full_name = EXCLUDED.full_name, role = EXCLUDED.role;
    """, list(instructors.values()))

    print(f"9. Inserting {len(timetable_records)} timetable records...")
    await conn.executemany("""
        INSERT INTO timetable (
            group_id, batch_id, classroom_id, course_id, session_type, faculty_code, day_of_week, slot_no, start_time, end_time, status
        ) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11);
    """, timetable_records)

    print("10. Re-creating indexes and views...")
    await conn.execute("ALTER TABLE timetable ENABLE TRIGGER trg_room_double_book;")
    
    # Create clean index that supports switching labs
    await conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_timetable_batch_day_slot 
        ON timetable (batch_id, day_of_week, slot_no);
    """)
    await conn.execute("""
        CREATE INDEX IF NOT EXISTS idx_timetable_faculty_code 
        ON timetable (faculty_code);
    """)

    # Recreate v_timetable_full with status
    await conn.execute("""
        CREATE OR REPLACE VIEW public.v_timetable_full AS
         SELECT t.timetable_id,
            t.group_id,
            NULL::character varying AS batch_id,
            lg.branch,
            t.day_of_week,
            t.slot_no,
            t.start_time,
            t.end_time,
            c.course_id,
            c.course_name,
            t.session_type,
            t.classroom_id,
            cl.block,
            cl.capacity,
            t.faculty_code,
            COALESCE(i.full_name, t.faculty_code) AS faculty_name,
            t.status
           FROM ((((public.timetable t
             JOIN public.lecture_group lg ON (((lg.group_id)::text = (t.group_id)::text)))
             JOIN public.course c ON (((c.course_id)::text = (t.course_id)::text)))
             LEFT JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
             LEFT JOIN public.instructor i ON (((i.faculty_code)::text = (t.faculty_code)::text)))
          WHERE (t.session_type = 'L'::bpchar)
        UNION ALL
         SELECT t.timetable_id,
            b.group_id,
            t.batch_id,
            b.branch,
            t.day_of_week,
            t.slot_no,
            t.start_time,
            t.end_time,
            c.course_id,
            c.course_name,
            t.session_type,
            t.classroom_id,
            cl.block,
            cl.capacity,
            t.faculty_code,
            COALESCE(i.full_name, t.faculty_code) AS faculty_name,
            t.status
           FROM ((((public.timetable t
             JOIN public.batch b ON (((b.batch_id)::text = (t.batch_id)::text)))
             JOIN public.course c ON (((c.course_id)::text = (t.course_id)::text)))
             LEFT JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
             LEFT JOIN public.instructor i ON (((i.faculty_code)::text = (t.faculty_code)::text)))
          WHERE (t.session_type = ANY (ARRAY['T'::bpchar, 'P'::bpchar]));
    """)

    # Recreate v_room_occupancy
    await conn.execute("""
        CREATE OR REPLACE VIEW public.v_room_occupancy AS
         SELECT t.classroom_id,
            cl.block,
            cl.capacity,
            t.day_of_week,
            t.slot_no,
            t.start_time,
            t.end_time,
            count(*) AS classes_in_slot
           FROM (public.timetable t
             JOIN public.classroom cl ON (((cl.classroom_id)::text = (t.classroom_id)::text)))
          GROUP BY t.classroom_id, cl.block, cl.capacity, t.day_of_week, t.slot_no, t.start_time, t.end_time;
    """)

    total_timetable = await conn.fetchval("SELECT COUNT(*) FROM timetable;")
    total_instructors = await conn.fetchval("SELECT COUNT(*) FROM instructor;")
    with_faculty = await conn.fetchval("SELECT COUNT(*) FROM timetable WHERE faculty_code IS NOT NULL;")
    switching_labs = await conn.fetchval("SELECT COUNT(*) FROM timetable WHERE status IN ('First Week', 'Second Week');")
    
    print("\n========== MIGRATION & RELOAD SUMMARY ==========")
    print(f"Total timetable rows: {total_timetable}")
    print(f"Total instructors: {total_instructors}")
    print(f"Rows with tagged faculty: {with_faculty}")
    print(f"Switching lab rows: {switching_labs}")
    
    await conn.close()

if __name__ == "__main__":
    asyncio.run(migrate_and_reload())
