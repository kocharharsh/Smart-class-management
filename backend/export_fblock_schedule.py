import asyncio
import asyncpg
import pandas as pd
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter

async def main():
    conn = await asyncpg.connect('postgresql://postgres:harsh246@localhost:5432/Class_management')
    
    rows = await conn.fetch('''
        SELECT 
            t.classroom_id,
            t.day_of_week,
            t.slot_no,
            to_char(t.start_time, 'HH24:MI') || ' - ' || to_char(t.end_time, 'HH24:MI') as time_slot,
            t.course_id,
            COALESCE(c.course_name, '') as course_name,
            t.session_type,
            COALESCE(t.batch_id, t.group_id) as entity,
            COALESCE(t.faculty_code, '') as faculty_code
        FROM timetable t
        LEFT JOIN course c ON t.course_id = c.course_id
        WHERE t.classroom_id ~ '^F[1-3][0-9]{2}$'
        ORDER BY t.classroom_id, 
            CASE t.day_of_week 
                WHEN 'MONDAY' THEN 1 
                WHEN 'TUESDAY' THEN 2 
                WHEN 'WEDNESDAY' THEN 3 
                WHEN 'THURSDAY' THEN 4 
                WHEN 'FRIDAY' THEN 5 
                ELSE 6 
            END,
            t.slot_no
    ''')
    
    wb = openpyxl.Workbook()
    # remove default sheet
    wb.remove(wb.active)
    
    # Styles
    header_fill = PatternFill(start_color="1F497D", end_color="1F497D", fill_type="solid")
    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    sub_fill = PatternFill(start_color="DCE6F1", end_color="DCE6F1", fill_type="solid")
    sub_font = Font(name="Calibri", size=11, bold=True, color="1F497D")
    center = Alignment(horizontal="center", vertical="center")
    left = Alignment(horizontal="left", vertical="center")
    thin_border = Border(
        left=Side(style='thin', color='D9D9D9'),
        right=Side(style='thin', color='D9D9D9'),
        top=Side(style='thin', color='D9D9D9'),
        bottom=Side(style='thin', color='D9D9D9')
    )
    
    # --- 1. SUMMARY SHEET ---
    ws_sum = wb.create_sheet(title="F-Block Summary")
    ws_sum.append(["F-BLOCK ALLOCATION SUMMARY"])
    ws_sum.merge_cells("A1:F1")
    ws_sum["A1"].font = Font(name="Calibri", size=16, bold=True, color="1F497D")
    ws_sum["A1"].alignment = Alignment(horizontal="center", vertical="center")
    ws_sum.row_dimensions[1].height = 30
    
    headers_sum = ["Floor", "Room Number", "Registered Capacity", "Total Weekly Classes", "Weekly Free Slots (out of 45)", "Status"]
    ws_sum.append([])
    ws_sum.append(headers_sum)
    for col in range(1, len(headers_sum) + 1):
        cell = ws_sum.cell(3, col)
        cell.fill = header_fill
        cell.font = header_font
        cell.alignment = center
    ws_sum.row_dimensions[3].height = 24
    
    # Get all F-Block classrooms
    c_rooms = await conn.fetch("SELECT classroom_id, capacity FROM classroom WHERE block = 'F-Block' ORDER BY classroom_id")
    room_counts = {}
    for r in rows:
        room_counts[r['classroom_id']] = room_counts.get(r['classroom_id'], 0) + 1
        
    row_idx = 4
    for r in c_rooms:
        rid = r['classroom_id']
        cap = r['capacity'] or 60
        floor_num = f"Floor {rid[1]}"
        cnt = room_counts.get(rid, 0)
        free_cnt = max(0, 45 - cnt)
        status = "Active" if cnt > 0 else "Free / Unallocated"
        
        ws_sum.append([floor_num, rid, cap, cnt, free_cnt, status])
        for col in range(1, 7):
            c = ws_sum.cell(row_idx, col)
            c.border = thin_border
            c.alignment = center if col in [1, 2, 3, 4, 5] else left
            if status != "Active":
                c.fill = PatternFill(start_color="FFF2CC", end_color="FFF2CC", fill_type="solid")
        row_idx += 1
        
    for col in ws_sum.columns:
        max_len = max(len(str(cell.value or '')) for cell in col)
        col_letter = get_column_letter(col[0].column)
        ws_sum.column_dimensions[col_letter].width = max(max_len + 3, 12)
        
    # --- 2. FLOOR DETAIL SHEETS ---
    floor_map = {
        "1": "Floor 1 (F101-F112)",
        "2": "Floor 2 (F201-F210)",
        "3": "Floor 3 (F301-F316)"
    }
    
    headers_detail = ["Room", "Day", "Slot", "Time Slot", "Course Code", "Course Name", "Type", "Batch / Group", "Faculty"]
    
    for fl_digit, fl_title in floor_map.items():
        ws_fl = wb.create_sheet(title=fl_title)
        ws_fl.append([f"F-BLOCK {fl_title.upper()} - CLASS SCHEDULE"])
        ws_fl.merge_cells("A1:I1")
        ws_fl["A1"].font = Font(name="Calibri", size=14, bold=True, color="1F497D")
        ws_fl["A1"].alignment = Alignment(horizontal="center", vertical="center")
        ws_fl.row_dimensions[1].height = 28
        
        ws_fl.append([])
        ws_fl.append(headers_detail)
        for col in range(1, len(headers_detail) + 1):
            cell = ws_fl.cell(3, col)
            cell.fill = header_fill
            cell.font = header_font
            cell.alignment = center
        ws_fl.row_dimensions[3].height = 22
        
        fl_rows = [r for r in rows if r['classroom_id'][1] == fl_digit]
        cur_row = 4
        for r in fl_rows:
            ws_fl.append([
                r['classroom_id'],
                r['day_of_week'],
                r['slot_no'],
                r['time_slot'],
                r['course_id'],
                r['course_name'],
                r['session_type'],
                r['entity'],
                r['faculty_code']
            ])
            for col in range(1, 10):
                c = ws_fl.cell(cur_row, col)
                c.border = thin_border
                c.alignment = center if col in [1, 2, 3, 4, 5, 7, 8] else left
            cur_row += 1
            
        for col in ws_fl.columns:
            max_len = max(len(str(cell.value or '')) for cell in col)
            col_letter = get_column_letter(col[0].column)
            ws_fl.column_dimensions[col_letter].width = max(max_len + 3, 11)

    wb.save('Timetables/F_Block_Class_Schedules.xlsx')
    print("Saved Timetables/F_Block_Class_Schedules.xlsx successfully!")
    await conn.close()

if __name__ == '__main__':
    asyncio.run(main())
