import asyncpg
from config import DATABASE_URL

pool = None

async def connect_db():
    global pool
    pool = await asyncpg.create_pool(DATABASE_URL)

async def disconnect_db():
    global pool
    if pool:
        await pool.close()

async def get_db_pool():
    return pool
