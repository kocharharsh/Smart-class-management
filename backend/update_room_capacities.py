import asyncio
import asyncpg
import os
from dotenv import load_dotenv

load_dotenv("d:/backend/Class manager/backend/.env")

async def main():
    conn = await asyncpg.connect(os.getenv("DATABASE_URL"))
    
    print("--- Calculating and Updating Room Capacities ---")
    
    # 1. Fetch group to batches mapping
    rows = await conn.fetch("""
        SELECT group_id, array_agg(DISTINCT batch_id) as batches 
        FROM batch 
        WHERE group_id IS NOT NULL 
        GROUP BY group_id
    """)
    group_to_batches = {r['group_id']: set(r['batches']) for r in rows}
    print(f"Loaded {len(group_to_batches)} lecture groups from 'batch' table.")
    
    # 2. Fetch all scheduled classes from timetable for daytime slots (1-11)
    timetable_rows = await conn.fetch("""
        SELECT classroom_id, day_of_week, slot_no, group_id, batch_id
        FROM timetable
        WHERE classroom_id IS NOT NULL AND slot_no <= 11
    """)
    
    # Group by room and slot
    room_slot_batches = {}
    for r in timetable_rows:
        rid = r['classroom_id']
        skey = (r['day_of_week'], r['slot_no'])
        if rid not in room_slot_batches:
            room_slot_batches[rid] = {}
        if skey not in room_slot_batches[rid]:
            room_slot_batches[rid][skey] = set()
            
        gid = r['group_id']
        bid = r['batch_id']
        if bid:
            room_slot_batches[rid][skey].add(bid)
        elif gid and gid in group_to_batches:
            room_slot_batches[rid][skey].update(group_to_batches[gid])
        elif gid:
            room_slot_batches[rid][skey].add(gid)

    # 3. Calculate max concurrent batches at a time for each room
    room_updates = []
    distribution = {}
    
    # Also fetch all classrooms currently in classroom table
    classrooms = await conn.fetch("SELECT classroom_id FROM classroom")
    
    for c in classrooms:
        rid = c['classroom_id']
        slots = room_slot_batches.get(rid, {})
        if slots:
            max_b = max([len(b) for b in slots.values()])
        else:
            # Fallback if no daytime slots: check all slots
            all_slots_rows = await conn.fetch("""
                SELECT day_of_week, slot_no, group_id, batch_id 
                FROM timetable 
                WHERE classroom_id = $1
            """, rid)
            tmp = {}
            for r in all_slots_rows:
                k = (r['day_of_week'], r['slot_no'])
                if k not in tmp:
                    tmp[k] = set()
                if r['batch_id']:
                    tmp[k].add(r['batch_id'])
                elif r['group_id'] and r['group_id'] in group_to_batches:
                    tmp[k].update(group_to_batches[r['group_id']])
                elif r['group_id']:
                    tmp[k].add(r['group_id'])
            max_b = max([len(b) for b in tmp.values()]) if tmp else 1
            
        max_b = max(max_b, 1) # Minimum 1 batch
        cap = max_b * 30      # Strength of 30 per batch
        room_updates.append((cap, rid))
        distribution[cap] = distribution.get(cap, 0) + 1

    # 4. Batch update classroom table
    await conn.executemany("""
        UPDATE classroom
        SET capacity = $1
        WHERE classroom_id = $2
    """, room_updates)
    
    print(f"\nSuccessfully updated capacities for {len(room_updates)} active classrooms in 'classroom' table.")
    print("\nCapacity Breakdown:")
    for cap in sorted(distribution.keys()):
        batches = cap // 30
        count = distribution[cap]
        print(f"  Capacity {cap:4} ({batches:2} batches * 30): {count:3} rooms")

    # 5. Verify sample rooms
    print("\nSample Room Capacities:")
    sample_ids = ['C102', 'L101', 'LP101', 'LT103', 'B302', 'L402', 'E101', 'F102', 'LT101', 'LT102']
    samples = await conn.fetch("SELECT classroom_id, capacity, block FROM classroom WHERE classroom_id = ANY($1) ORDER BY capacity, classroom_id", sample_ids)
    for s in samples:
        print(f"  Room {s['classroom_id']:12} ({s['block']:12}) -> Capacity: {s['capacity']:4} ({s['capacity']//30} batches)")

    await conn.close()

if __name__ == "__main__":
    asyncio.run(main())
