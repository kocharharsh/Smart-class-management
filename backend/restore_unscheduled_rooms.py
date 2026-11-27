import asyncio
import asyncpg
import os
from dotenv import load_dotenv

load_dotenv("d:/backend/Class manager/backend/.env")

async def main():
    conn = await asyncpg.connect(os.getenv("DATABASE_URL"))
    
    rows = await conn.fetch("SELECT classroom_id, capacity, block FROM classroom_unassigned")
    print(f"Found {len(rows)} rooms in 'classroom_unassigned'. Restoring...")
    
    if rows:
        await conn.executemany("""
            INSERT INTO classroom (classroom_id, capacity, block)
            VALUES ($1, $2, $3)
            ON CONFLICT (classroom_id) DO UPDATE
            SET capacity = EXCLUDED.capacity, block = EXCLUDED.block
        """, [(r['classroom_id'], r['capacity'], r['block']) for r in rows])
        
        await conn.execute("DELETE FROM classroom_unassigned")
        print(f"Restored {len(rows)} rooms back to 'classroom'.")
        
    total = await conn.fetchval("SELECT COUNT(*) FROM classroom")
    print(f"Total classrooms now in 'classroom': {total}")
    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
