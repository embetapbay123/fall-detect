import aiosqlite
from config import DATABASE_URL

async def connect_db():
    async with aiosqlite.connect(DATABASE_URL) as db:
        await db.execute("""
        CREATE TABLE IF NOT EXISTS fall_events (
            id TEXT PRIMARY KEY,
            device_id TEXT NOT NULL,
            detected_at TEXT NOT NULL,
            confidence REAL,
            confirmed BOOLEAN DEFAULT NULL,
            snapshot TEXT,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP
        )
        """)
        await db.execute("""
        CREATE TABLE IF NOT EXISTS devices (
            device_id TEXT PRIMARY KEY,
            status TEXT DEFAULT 'offline',
            last_seen TEXT DEFAULT CURRENT_TIMESTAMP
        )
        """)
        await db.execute("""
        CREATE TABLE IF NOT EXISTS fcm_tokens (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            user_id TEXT NOT NULL,
            token TEXT NOT NULL UNIQUE,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP
        )
        """)
        # Bảng liên hệ khẩn cấp
        await db.execute("""
        CREATE TABLE IF NOT EXISTS emergency_contacts (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            name TEXT NOT NULL,
            phone TEXT NOT NULL UNIQUE,
            sms_enabled INTEGER DEFAULT 1,
            call_enabled INTEGER DEFAULT 1,
            created_at TEXT DEFAULT CURRENT_TIMESTAMP
        )
        """)
        await db.commit()
        await db.execute("CREATE INDEX IF NOT EXISTS idx_events_device ON fall_events(device_id)")
        await db.execute("CREATE INDEX IF NOT EXISTS idx_events_time ON fall_events(detected_at DESC)")
        await db.commit()

async def disconnect_db():
    pass

async def get_db_pool():
    db = await aiosqlite.connect(DATABASE_URL)
    db.row_factory = aiosqlite.Row
    try:
        yield db
    finally:
        await db.close()
