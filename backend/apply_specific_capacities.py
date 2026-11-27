import asyncio
import asyncpg
import os
from dotenv import load_dotenv

load_dotenv("d:/backend/Class manager/backend/.env")

NEW_CAPACITIES = {
    # lt 101 - 103 has capacity of 500
    "LT101": 500,
    "LT102": 500,
    "LT103": 500,
    # lt 301-303, lp106 a capacity of 250
    "LT301": 250,
    "LT302": 250,
    "LT303": 250,
    "LP106": 250,
    # l302, l408, l002, l102 a capacity of 30
    "L302": 30,
    "L408": 30,
    "L002": 30,
    "L102": 30,
    # g325
    "G325": 60,
}

async def main():
    conn = await asyncpg.connect(os.getenv("DATABASE_URL"))
    
    print("--- Updating Specific Room Capacities as Requested ---")
    for room_id, cap in NEW_CAPACITIES.items():
        old_cap = await conn.fetchval("SELECT capacity FROM classroom WHERE classroom_id = $1", room_id)
        await conn.execute("UPDATE classroom SET capacity = $1 WHERE classroom_id = $2", cap, room_id)
        print(f"Room {room_id:8}: updated capacity from {old_cap} -> {cap}")

    print("\nVerification in classroom table:")
    rows = await conn.fetch("""
        SELECT classroom_id, block, capacity 
        FROM classroom 
        WHERE classroom_id = ANY($1)
        ORDER BY capacity DESC, classroom_id
    """, list(NEW_CAPACITIES.keys()))
    for r in rows:
        print(f"  {r['classroom_id']:8} ({r['block']:10}) : capacity = {r['capacity']}")
        
    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
