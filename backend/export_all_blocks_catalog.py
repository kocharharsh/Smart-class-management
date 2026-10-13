import asyncio
import asyncpg
import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
from openpyxl.utils import get_column_letter

async def main():
    conn = await asyncpg.connect("postgresql://postgres:harsh246@localhost:5432/Class_management")
    
    # 1. Fetch all classrooms
    classrooms = await conn.fetch("""
        SELECT c.classroom_id, c.capacity, c.block, count(t.timetable_id) as session_count
        FROM classroom c
        LEFT JOIN timetable t ON c.classroom_id = t.classroom_id
        GROUP BY c.classroom_id, c.capacity, c.block
        ORDER BY c.block, c.classroom_id
    """)
    
    wb = openpyxl.Workbook()
    wb.remove(wb.active)  # remove default sheet
    
    # Styles
    header_fill = PatternFill(start_color="1F497D", end_color="1F497D", fill_type="solid")
    header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
    center = Alignment(horizontal="center", vertical="center")
    left = Alignment(horizontal="left", vertical="center")
    thin_border = Border(
        left=Side(style='thin', color='D9D9D9'),
        right=Side(style='thin', color='D9D9D9'),
        top=Side(style='thin', color='D9D9D9'),
        bottom=Side(style='thin', color='D9D9D9')
    )
    
    # --- SUMMARY SHEET ---
    ws_sum = wb.create_sheet(title="Campus Blocks Summary")
    ws_sum.append(["THAPAR UNIVERSITY - CAMPUS CLASSROOM MASTER SUMMARY"])
    ws_sum.merge_cells("A1:E1")
    ws_sum["A1"].font = Font(name="Calibri", size=15, bold=True, color="1F497D")
    ws_sum["A1"].alignment = center
    ws_sum.row_dimensions[1].height = 30
    
    headers_sum = ["Block Name", "Total Classrooms", "Total Weekly Scheduled Sessions", "Weekly Free Slots (out of 45/room)", "Status"]
    ws_sum.append([])
    ws_sum.append(headers_sum)
    for col in range(1, len(headers_sum) + 1):
        cell = ws_sum.cell(3, col)
        cell.fill = header_fill
        cell.font = header_font
        cell.alignment = center
    ws_sum.row_dimensions[3].height = 24
    
    # Group by block
    blocks = {}
    for r in classrooms:
        b = r['block']
        if b not in blocks:
            blocks[b] = []
        blocks[b].append(r)
        
    row_idx = 4
    for bname in sorted(blocks.keys()):
        rlist = blocks[bname]
        total_rooms = len(rlist)
        total_sessions = sum(r['session_count'] for r in rlist)
        total_slots = total_rooms * 45
        free_slots = max(0, total_slots - total_sessions)
        status = "Active Academic Block"
        
        ws_sum.append([bname, total_rooms, total_sessions, free_slots, status])
        for col in range(1, 6):
            c = ws_sum.cell(row_idx, col)
            c.border = thin_border
            c.alignment = center if col in [2, 3, 4] else left
        row_idx += 1
        
    for col in ws_sum.columns:
        max_len = max(len(str(cell.value or '')) for cell in col)
        col_letter = get_column_letter(col[0].column)
        ws_sum.column_dimensions[col_letter].width = max(max_len + 3, 14)
        
    # --- BLOCK DETAIL SHEETS ---
    headers_detail = ["Room ID", "Block", "Capacity", "Weekly Sessions", "Free Slots (out of 45)", "Status"]
    for bname in sorted(blocks.keys()):
        # Excel sheet name max 31 chars
        sheet_title = bname[:31]
        ws_b = wb.create_sheet(title=sheet_title)
        ws_b.append([f"{bname.upper()} - ROOM INVENTORY"])
        ws_b.merge_cells("A1:F1")
        ws_b["A1"].font = Font(name="Calibri", size=13, bold=True, color="1F497D")
        ws_b["A1"].alignment = center
        ws_b.row_dimensions[1].height = 26
        
        ws_b.append([])
        ws_b.append(headers_detail)
        for col in range(1, len(headers_detail) + 1):
            cell = ws_b.cell(3, col)
            cell.fill = header_fill
            cell.font = header_font
            cell.alignment = center
        ws_b.row_dimensions[3].height = 22
        
        cur_row = 4
        for r in blocks[bname]:
            cnt = r['session_count']
            free_cnt = max(0, 45 - cnt)
            status = "Occupied / Active" if cnt > 0 else "Free / Available"
            ws_b.append([r['classroom_id'], r['block'], r['capacity'], cnt, free_cnt, status])
            for col in range(1, 7):
                c = ws_b.cell(cur_row, col)
                c.border = thin_border
                c.alignment = center if col in [1, 2, 3, 4, 5] else left
                if status == "Free / Available":
                    c.fill = PatternFill(start_color="FFF2CC", end_color="FFF2CC", fill_type="solid")
            cur_row += 1
            
        for col in ws_b.columns:
            max_len = max(len(str(cell.value or '')) for cell in col)
            col_letter = get_column_letter(col[0].column)
            ws_b.column_dimensions[col_letter].width = max(max_len + 3, 12)

    output_path = "Timetables/Campus_Classrooms_Master_Catalog.xlsx"
    wb.save(output_path)
    print(f"Saved master catalog: {output_path}")
    await conn.close()

if __name__ == '__main__':
    asyncio.run(main())
