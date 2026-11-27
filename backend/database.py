import os
import asyncpg
from dotenv import load_dotenv

# Ensure .env is loaded regardless of working directory
env_path = os.path.join(os.path.dirname(__file__), ".env")
load_dotenv(env_path)
load_dotenv()

DATABASE_URL = os.getenv("DATABASE_URL", "postgresql://postgres:harsh246@localhost:5432/Class_management")

class Database:
    def __init__(self):
        self.pool = None

    async def connect(self):
        if not DATABASE_URL:
            raise ValueError("DATABASE_URL environment variable is not set")
        self.pool = await asyncpg.create_pool(dsn=DATABASE_URL)

    async def disconnect(self):
        if self.pool:
            await self.pool.close()

    async def fetch(self, query, *args):
        async with self.pool.acquire() as connection:
            return await connection.fetch(query, *args)

    async def fetchrow(self, query, *args):
        async with self.pool.acquire() as connection:
            return await connection.fetchrow(query, *args)

    async def fetchval(self, query, *args):
        async with self.pool.acquire() as connection:
            return await connection.fetchval(query, *args)

    async def execute(self, query, *args):
        async with self.pool.acquire() as connection:
            return await connection.execute(query, *args)

db = Database()
