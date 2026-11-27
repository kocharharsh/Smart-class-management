import asyncio
import asyncpg
import os
from dotenv import load_dotenv

load_dotenv("d:/backend/Class manager/backend/.env")

async def main():
    conn = await asyncpg.connect(os.getenv("DATABASE_URL"))
    
    # 1. Create classroom_unassigned table to safely store temporarily removed rooms
    await conn.execute("""
        CREATE TABLE IF NOT EXISTS classroom_unassigned (
            classroom_id VARCHAR(50) PRIMARY KEY,
            capacity INT,
            block VARCHAR(50),
            removed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
            reason TEXT DEFAULT 'Temporarily removed: No classes scheduled in master combined timetable'
        );
    """)
    
    # 2. Identify rooms in classroom that have 0 scheduled classes in timetable
    unused_rooms = await conn.fetch("""
        SELECT c.classroom_id, c.capacity, c.block
        FROM classroom c
        LEFT JOIN timetable t ON c.classroom_id = t.classroom_id
        WHERE t.classroom_id IS NULL
        ORDER BY c.block, c.classroom_id
    """)
    print(f"Found {len(unused_rooms)} classrooms with zero scheduled classes.")
    
    if unused_rooms:
        # 3. Insert into classroom_unassigned backup table
        await conn.executemany("""
            INSERT INTO classroom_unassigned (classroom_id, capacity, block)
            VALUES ($1, $2, $3)
            ON CONFLICT (classroom_id) DO UPDATE 
            SET capacity = EXCLUDED.capacity, block = EXCLUDED.block, removed_at = CURRENT_TIMESTAMP
        """, [(r['classroom_id'], r['capacity'], r['block']) for r in unused_rooms])
        
        # 4. Remove from active classroom table
        unused_ids = [r['classroom_id'] for r in unused_rooms]
        deleted = await conn.execute("""
            DELETE FROM classroom
            WHERE classroom_id = ANY($1)
        """, unused_ids)
        print(f"Temporarily removed {deleted} rooms from 'classroom' table.")
    
    # Verify remaining classrooms in classroom table
    remaining = await conn.fetchval("SELECT COUNT(*) FROM classroom")
    unassigned_count = await conn.fetchval("SELECT COUNT(*) FROM classroom_unassigned")
    print(f"Active classrooms now in 'classroom': {remaining}")
    print(f"Classrooms stored in 'classroom_unassigned': {unassigned_count}")
    
    # Verify every remaining classroom has scheduled classes
    check = await conn.fetchval("""
        SELECT COUNT(*) 
        FROM classroom c 
        LEFT JOIN timetable t ON c.classroom_id = t.classroom_id 
        WHERE t.classroom_id IS NULL
    """)
    print(f"Unscheduled classrooms remaining in 'classroom': {check} (should be 0)")

    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
