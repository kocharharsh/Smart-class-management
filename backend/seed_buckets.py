import asyncio
import os
from dotenv import load_dotenv
import asyncpg

load_dotenv()

# Complete Buckets definition for CS branches (COE, COPC, AIML, AIDS, CSE, etc.)
CS_BUCKETS = {
    "High Performance Computing": {
        5: [("UCS531", "CLOUD COMPUTING", "Elective I")],
        6: [("UCS635", "GPU COMPUTING", "Elective II"), ("UCS645", "PARALLEL & DISTRIBUTED COMPUTING", "Elective III")],
        7: [("UCS751", "SIMULATION & MODELLING", "Elective IV")]
    },
    "Computer Animation and Gaming": {
        5: [("UCS532", "COMPUTER VISION", "Elective I")],
        6: [("UCS636", "3D MODELLING AND ANIMATION", "Elective II"), ("UCS646", "GAME DESIGN & DEVELOPMENT", "Elective III")],
        7: [("UCS752", "AUGMENTED AND VIRTUAL REALITY", "Elective IV")]
    },
    "Information and Cyber Security": {
        5: [("UCS534", "COMPUTER & NETWORK SECURITY", "Elective I")],
        6: [("UCS638", "SECURE CODING", "Elective II"), ("UCS648", "CYBER FORENSICS", "Elective III")],
        7: [("UCS754", "BLOCKCHAIN TECHNOLOGY AND APPLICATIONS", "Elective IV")]
    },
    "Mathematics and Computing": {
        5: [("UMC512", "MATHEMATICAL MODELING AND SIMULATION", "Elective I")],
        6: [("UMC622", "MATRIX COMPUTATION", "Elective II"), ("UMC632", "FINANCIAL MATHEMATICS", "Elective III")],
        7: [("UMC742", "COMPUTATIONAL NUMBER THEORY", "Elective IV")]
    },
    "Data Science": {
        5: [("UCS548", "FOUNDATION OF DATA SCIENCE", "Elective I")],
        6: [("UCS654", "PREDICTIVE ANALYTICS USING STATISTICS", "Elective II"), ("UCS761", "DEEP LEARNING", "Elective III")],
        7: [("UCS772", "DATA SCIENCE: COMPUTER VISION & NLP", "Elective IV")]
    },
    "Financial Derivative (Future First Collaboration)": {
        5: [("UCS539", "FINANCE, ACCOUNTING AND VALUATION", "Elective I")],
        6: [("UCS675", "FINANCIAL MARKETS AND PORTFOLIO THEORY", "Elective II"), ("UCS658", "DERIVATIVES PRICING, TRADING AND STRATEGIES", "Elective III")],
        7: [("UMC743", "QUANTITATIVE AND STATISTICAL METHODS FOR FINANCE", "Elective IV")]
    },
    "DevOps and Continuous Delivery (Xebia Collaboration)": {
        5: [("UCS537", "SOURCE CODE MANAGEMENT", "Elective I")],
        6: [("UCS659", "BUILD AND RELEASE MANAGEMENT", "Elective II"), ("UCS660", "CONTINUOUS INTEGRATION AND CONTINUOUS DEPLOYMENT", "Elective III")],
        7: [("UCS758", "SYSTEM PROVISIONING AND CONFIGURATION MANAGEMENT", "Elective IV")]
    },
    "Full Stack Development (Xebia Collaboration)": {
        5: [("UCS542", "UI & UX SPECIALIST", "Elective I")],
        6: [("UCS661", "DATABASE ENGINEER", "Elective II"), ("UCS662", "TEST AUTOMATION", "Elective III")],
        7: [("UCS745", "CLOUD & DEVOPS", "Elective IV")]
    },
    "Conversational AI (NVIDIA Collaboration)": {
        5: [("UCS551", "CONVERSATIONAL AI: ACCELERATED DATA SCIENCE", "Elective I")],
        6: [("UCS664", "CONVERSATIONAL AI: NATURAL LANGUAGE PROCESSING", "Elective II"), ("UCS749", "CONVERSATIONAL AI: SPEECH PROCESSING & SYNTHESIS", "Elective III")],
        7: [("UCS748", "GENERATIVE AI", "Elective IV")]
    },
    "Robotics and Edge AI (NVIDIA Collaboration)": {
        5: [("UCS547", "EDGE AI AND ROBOTICS: ACCELERATED DATA SCIENCE", "Elective I")],
        6: [("UCS668", "EDGE AI AND ROBOTICS: DATA CENTRE VISION", "Elective II"), ("UCS671", "EDGE AI AND ROBOTICS: EMBEDDED VISION", "Elective III")],
        7: [("UCS760", "EDGE AI AND ROBOTICS: REINFORCEMENT LEARNING & CONVERSATIONAL AI", "Elective IV")]
    },
    "Cyber Forensics and Ethical Hacking (EC-Council)": {
        5: [("UCS550", "NETWORK DEFENCE", "Elective I")],
        6: [("UCS673", "ETHICAL HACKING-1", "Elective II"), ("UCS674", "ETHICAL HACKING-II", "Elective III")],
        7: [("UCS750", "COMPUTER HACKING AND FORENSIC INVESTIGATION", "Elective IV")]
    },
    "Intelligent Transport Systems / Connected Vehicles": {
        5: [("UEC646", "NETWORK AND COMMUNICATION FOR CONNECTED VEHICLES", "Elective I")],
        6: [("UCS678", "INTELLIGENT TRANSPORTATION SYSTEMS", "Elective II"), ("UCS679", "DATA ANALYTICS IN AUTOMOBILE ENGINEERING", "Elective III")],
        7: [("UCS762", "CYBER SECURITY FOR MOBILITY SYSTEMS", "Elective IV")]
    }
}

# Industry collaborative buckets for ENC, ECE, EVD
EC_INDUSTRY_BUCKETS = {
    "Financial Derivative (Future First Collaboration)": {
        5: [("UCS539", "FINANCE, ACCOUNTING AND VALUATION", "Elective I")],
        6: [("UCS675", "FINANCIAL MARKETS AND PORTFOLIO THEORY", "Elective II")]
    },
    "DevOps and Continuous Delivery (Xebia Collaboration)": {
        5: [("UCS537", "SOURCE CODE MANAGEMENT", "Elective I")],
        6: [("UCS659", "BUILD AND RELEASE MANAGEMENT", "Elective II")]
    },
    "Full Stack Development (Xebia Collaboration)": {
        5: [("UCS542", "UI & UX SPECIALIST", "Elective I")],
        6: [("UCS661", "DATABASE ENGINEER", "Elective II")]
    },
    "Conversational AI (NVIDIA Collaboration)": {
        5: [("UCS551", "CONVERSATIONAL AI: ACCELERATED DATA SCIENCE", "Elective I")],
        6: [("UCS664", "CONVERSATIONAL AI: NATURAL LANGUAGE PROCESSING", "Elective II")]
    },
    "Edge AI & Robotics (NVIDIA Collaboration)": {
        5: [("UCS547", "EDGE AI AND ROBOTICS: ACCELERATED DATA SCIENCE", "Elective I")],
        6: [("UCS668", "EDGE AI AND ROBOTICS: DATA CENTRE VISION", "Elective II")]
    },
    "Smart Autonomous Electric Vehicle System (VOLVO Collaboration)": {
        5: [("UEC646", "NETWORK AND COMMUNICATION FOR CONNECTED VEHICLES", "Elective I")],
        6: [("UEC647", "MODEL BASED SYSTEM DESIGN", "Elective II"), ("UME625", "ALTERNATIVE FUELS FOR VEHICLES", "Elective III")],
        7: [("UCS762", "CYBER SECURITY FOR MOBILITY SYSTEMS", "Elective IV")]
    }
}

GENERIC_ELECTIVES = [
    ("UHU016", "INTRODUCTORY COURSE IN FRENCH"),
    ("UHU017", "INTRODUCTION TO COGNITIVE SCIENCE"),
    ("UHU018", "INTRODUCTION TO CORPORATE FINANCE"),
    ("UCS002", "INTRODUCTION TO CYBER SECURITY"),
    ("UPH064", "NANO SCIENCE AND NANO- MATERIALS"),
    ("UEN006", "TECHNOLOGIES FOR SUSTAINABLE DEVELOPMENT"),
    ("UMA069", "GRAPH THEORY AND APPLICATIONS"),
    ("UBT510", "BIOLOGY FOR ENGINEERS"),
    ("UMA070", "ADVANCED NUMERICAL METHODS"),
    ("UTD004", "CAMPUS 2 CORPORATE"),
    ("UHU051", "CREATIVE WRITING"),
    ("UCS701", "THEORY OF COMPUTATION"),
    ("UCS617", "MICROPROCESSOR-BASED SYSTEMS DESIGN"),
    ("UMA035", "OPTIMIZATION TECHNIQUES")
]

async def migrate():
    conn = await asyncpg.connect(os.getenv("DATABASE_URL"))
    print("Connected to database...")

    # Collect all courses to ensure in `course` table
    all_courses = {}
    for bucket, sems in CS_BUCKETS.items():
        for sem, courses in sems.items():
            for cid, cname, _ in courses:
                all_courses[cid] = cname

    for bucket, sems in EC_INDUSTRY_BUCKETS.items():
        for sem, courses in sems.items():
            for cid, cname, _ in courses:
                all_courses[cid] = cname

    for cid, cname in GENERIC_ELECTIVES:
        all_courses[cid] = cname

    # 1. Ensure courses exist in course table
    for cid, cname in all_courses.items():
        await conn.execute("""
            INSERT INTO course (course_id, course_name, department)
            VALUES ($1, $2, 'Elective')
            ON CONFLICT (course_id) DO UPDATE SET course_name = EXCLUDED.course_name
        """, cid, cname)
    print(f"Ensured {len(all_courses)} courses exist in course table.")

    # 2. Add columns if not exist
    await conn.execute("""
        ALTER TABLE course_elective ADD COLUMN IF NOT EXISTS bucket_name VARCHAR(150);
        ALTER TABLE course_elective ADD COLUMN IF NOT EXISTS elective_type VARCHAR(20) DEFAULT 'MAIN';
        ALTER TABLE course_elective ADD COLUMN IF NOT EXISTS semester INT;
        ALTER TABLE course_elective ADD COLUMN IF NOT EXISTS elective_label VARCHAR(50);
    """)
    print("course_elective columns updated.")

    # 3. Clear existing course_elective and rebuild with clean structured data
    await conn.execute("TRUNCATE TABLE course_elective RESTART IDENTITY")

    cs_programs = ['COE', 'COPC', 'AIML', 'AIDS', 'CSE', 'GLOBAL']
    ec_programs = ['ENC', 'ECE', 'EVD']

    # Insert CS buckets
    for prog in cs_programs:
        for bucket, sems in CS_BUCKETS.items():
            for sem, courses in sems.items():
                for cid, cname, label in courses:
                    await conn.execute("""
                        INSERT INTO course_elective 
                        (course_id, program, basket_name, focus_area, bucket_name, elective_type, semester, elective_label)
                        VALUES ($1, $2, $3, $4, $5, 'MAIN', $6, $7)
                    """, cid, prog, label.upper(), bucket, bucket, sem, label)

        # Generic electives for CS
        for cid, _ in GENERIC_ELECTIVES:
            await conn.execute("""
                INSERT INTO course_elective 
                (course_id, program, basket_name, focus_area, bucket_name, elective_type, semester, elective_label)
                VALUES ($1, $2, 'GENERIC ELECTIVE', 'General Elective', 'GENERIC ELECTIVE', 'GENERAL', 5, 'Generic Elective')
            """, cid, prog)

    # Insert EC buckets
    for prog in ec_programs:
        for bucket, sems in EC_INDUSTRY_BUCKETS.items():
            for sem, courses in sems.items():
                for cid, cname, label in courses:
                    await conn.execute("""
                        INSERT INTO course_elective 
                        (course_id, program, basket_name, focus_area, bucket_name, elective_type, semester, elective_label)
                        VALUES ($1, $2, $3, $4, $5, 'MAIN', $6, $7)
                    """, cid, prog, label.upper(), bucket, bucket, sem, label)

        # Generic electives for EC
        for cid, _ in GENERIC_ELECTIVES:
            await conn.execute("""
                INSERT INTO course_elective 
                (course_id, program, basket_name, focus_area, bucket_name, elective_type, semester, elective_label)
                VALUES ($1, $2, 'GENERIC ELECTIVE', 'General Elective', 'GENERIC ELECTIVE', 'GENERAL', 5, 'Generic Elective')
            """, cid, prog)

    total_rows = await conn.fetchval("SELECT count(*) FROM course_elective")
    print(f"Migration completed! Total rows in course_elective: {total_rows}")

    await conn.close()

if __name__ == "__main__":
    asyncio.run(migrate())
