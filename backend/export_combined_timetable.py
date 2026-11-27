import asyncio
import asyncpg
import pandas as pd
import openpyxl

async def generate_combined():
    conn = await asyncpg.connect("postgresql://postgres:harsh246@localhost:5432/Class_management")
    
    query = """
        SELECT 
            COALESCE(b.year, lg.year) AS "Year",
            COALESCE(b.branch, lg.branch) AS "Branch",
            COALESCE(t.group_id, b.group_id) AS "Lecture Group",
            COALESCE(t.batch_id, 'ALL') AS "Batch",
            t.day_of_week AS "Day",
            t.slot_no AS "Slot No",
            t.start_time AS "Start Time",
            t.end_time AS "End Time",
            t.course_id AS "Course Code",
            COALESCE(c.course_name, '') AS "Course Name",
            CASE t.session_type 
                WHEN 'L' THEN 'Lecture' 
                WHEN 'T' THEN 'Tutorial' 
                WHEN 'P' THEN 'Practical' 
                ELSE t.session_type 
            END AS "Session Type",
            t.classroom_id AS "Classroom",
            cr.block AS "Block",
            t.faculty_code AS "Faculty Code",
            COALESCE(i.full_name, '') AS "Faculty Name",
            COALESCE(t.status, '') AS "Status"
        FROM timetable t
        LEFT JOIN batch b ON t.batch_id = b.batch_id
        LEFT JOIN lecture_group lg ON t.group_id = lg.group_id
        LEFT JOIN course c ON t.course_id = c.course_id
        LEFT JOIN classroom cr ON t.classroom_id = cr.classroom_id
        LEFT JOIN instructor i ON t.faculty_code = i.faculty_code
        ORDER BY "Year", "Branch", "Lecture Group", "Day", "Slot No", "Batch";
    """
    
    records = await conn.fetch(query)
    print(f"Total records fetched from database: {len(records)}")
    
    df = pd.DataFrame([dict(r) for r in records])
    output_path = "Timetables/Combined_Timetable_July_to_Dec_2026.xlsx"
    
    with pd.ExcelWriter(output_path, engine="openpyxl") as writer:
        # 1. Master sheet with all data
        df.to_excel(writer, sheet_name="Master Combined", index=False)
        
        # 2. Individual sheets per year
        for yr in sorted(df["Year"].dropna().unique()):
            yr_df = df[df["Year"] == yr]
            sheet_title = f"{int(yr)}th Year" if int(yr) > 3 else f"{int(yr)}st Year" if int(yr) == 1 else f"{int(yr)}nd Year" if int(yr) == 2 else f"{int(yr)}rd Year"
            yr_df.to_excel(writer, sheet_name=sheet_title, index=False)
            
    print(f"Successfully generated: {output_path}")
    await conn.close()

if __name__ == '__main__':
    asyncio.run(generate_combined())
