"""
Router quản lý sự kiện té ngã.
Endpoints:
  POST /events/           → tạo event (từ Edge AI, dùng API Key)
  GET  /events/           → danh sách (JWT)
  GET  /events/stats      → thống kê theo ngày/tuần (JWT)
  GET  /events/export/csv → xuất CSV (JWT)
  GET  /events/{id}       → chi tiết (JWT)
  PATCH /events/{id}      → confirm/reject (JWT)
"""
from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import StreamingResponse
from typing import List
import json, uuid, csv, io
from datetime import datetime, timezone, timedelta

from auth import verify_api_key, verify_jwt
from database import get_db_pool
from models.event import FallEventCreate, FallEventResponse, FallEventDetail
from services.ws_manager import events_manager
from services.notifier import send_push_notification
from services.stringee_alert import dispatch_emergency_alerts

router = APIRouter()


# ── CREATE EVENT ───────────────────────────────────────────────
@router.post("/", status_code=201)
async def create_event(
    event: FallEventCreate,
    db=Depends(get_db_pool),
    api_key: str = Depends(verify_api_key)
):
    snapshot_json = json.dumps(event.snapshot)
    new_id   = str(uuid.uuid4())
    now_str  = datetime.utcnow().isoformat()
    detected = event.detected_at.isoformat()

    await db.execute(
        """INSERT INTO fall_events (id, device_id, detected_at, confidence, snapshot, created_at)
           VALUES (?, ?, ?, ?, ?, ?)""",
        (new_id, event.device_id, detected, event.confidence, snapshot_json, now_str)
    )
    await db.commit()

    async with db.execute(
        "SELECT id, device_id, detected_at, confidence, confirmed, created_at FROM fall_events WHERE id = ?",
        (new_id,)
    ) as cur:
        row = await cur.fetchone()
    event_dict = dict(row)

    # ── Push Notification (FCM) ────────────────────────────────
    async with db.execute("SELECT token FROM fcm_tokens") as cur:
        tokens = [t["token"] for t in await cur.fetchall()]
    await send_push_notification(
        tokens=tokens,
        title="⚠️ CẢNH BÁO TÉ NGÃ",
        body=f"Phát hiện té ngã từ thiết bị {event.device_id}!",
        data={"event_id": new_id}
    )

    # ── Twilio SMS + Voice Call ────────────────────────────────
    async with db.execute(
        "SELECT name, phone, sms_enabled, call_enabled FROM emergency_contacts"
    ) as cur:
        contacts = [dict(r) for r in await cur.fetchall()]
    if contacts:
        await dispatch_emergency_alerts(
            contacts=contacts,
            device_id=event.device_id,
            detected_at=detected,
            confidence=event.confidence
        )

    # ── Broadcast WebSocket ────────────────────────────────────
    await events_manager.broadcast({
        "type": "NEW_FALL_EVENT",
        "data": event_dict
    })

    return {"message": "Event created", "id": new_id}


# ── LIST EVENTS ────────────────────────────────────────────────
@router.get("/", response_model=List[FallEventResponse])
async def get_events(
    limit: int = 50,
    offset: int = 0,
    device_id: str | None = None,
    confirmed: str | None = None,  # "true" | "false" | "null"
    db=Depends(get_db_pool),
    _=Depends(verify_jwt)
):
    query = "SELECT id, device_id, detected_at, confidence, confirmed, created_at FROM fall_events WHERE 1=1"
    params = []
    if device_id:
        query += " AND device_id = ?"; params.append(device_id)
    if confirmed == "true":
        query += " AND confirmed = 1"
    elif confirmed == "false":
        query += " AND confirmed = 0"
    elif confirmed == "null":
        query += " AND confirmed IS NULL"
    query += " ORDER BY detected_at DESC LIMIT ? OFFSET ?"
    params += [limit, offset]

    async with db.execute(query, params) as cur:
        rows = await cur.fetchall()
    return [dict(r) for r in rows]


# ── STATISTICS ─────────────────────────────────────────────────
@router.get("/stats", summary="Thống kê sự kiện té ngã")
async def get_stats(days: int = 7, db=Depends(get_db_pool), _=Depends(verify_jwt)):
    since = (datetime.utcnow() - timedelta(days=days)).isoformat()

    # Tổng + theo ngày
    async with db.execute(
        "SELECT COUNT(*) as total FROM fall_events WHERE detected_at >= ?", (since,)
    ) as cur:
        total = (await cur.fetchone())["total"]

    async with db.execute(
        "SELECT COUNT(*) as cnt FROM fall_events WHERE detected_at >= ? AND confirmed = 1", (since,)
    ) as cur:
        confirmed_count = (await cur.fetchone())["cnt"]

    async with db.execute(
        "SELECT COUNT(*) as cnt FROM fall_events WHERE detected_at >= ? AND confirmed = 0", (since,)
    ) as cur:
        false_alarm_count = (await cur.fetchone())["cnt"]

    # Theo ngày (7 ngày gần nhất)
    async with db.execute("""
        SELECT substr(detected_at, 1, 10) as day, COUNT(*) as count
        FROM fall_events
        WHERE detected_at >= ?
        GROUP BY day
        ORDER BY day ASC
    """, (since,)) as cur:
        daily = [dict(r) for r in await cur.fetchall()]

    return {
        "period_days": days,
        "total": total,
        "confirmed": confirmed_count,
        "false_alarm": false_alarm_count,
        "pending": total - confirmed_count - false_alarm_count,
        "daily": daily,
    }


# ── CSV EXPORT ─────────────────────────────────────────────────
@router.get("/export/csv", summary="Xuất dữ liệu CSV")
async def export_csv(
    days: int = 30,
    db=Depends(get_db_pool),
    _=Depends(verify_jwt)
):
    since = (datetime.utcnow() - timedelta(days=days)).isoformat()
    async with db.execute("""
        SELECT id, device_id, detected_at, confidence, confirmed, created_at
        FROM fall_events WHERE detected_at >= ? ORDER BY detected_at DESC
    """, (since,)) as cur:
        rows = await cur.fetchall()

    output = io.StringIO()
    writer = csv.writer(output)
    writer.writerow(["ID", "Device", "Detected At", "Confidence (%)", "Status", "Created At"])
    for r in rows:
        status = "Confirmed" if r["confirmed"] == 1 else ("False Alarm" if r["confirmed"] == 0 else "Pending")
        writer.writerow([
            r["id"], r["device_id"], r["detected_at"],
            f"{(r['confidence'] or 0)*100:.1f}",
            status, r["created_at"]
        ])

    output.seek(0)
    filename = f"fall_events_{datetime.utcnow().strftime('%Y%m%d')}.csv"
    return StreamingResponse(
        iter([output.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": f"attachment; filename={filename}"}
    )


# ── GET DETAIL ─────────────────────────────────────────────────
@router.get("/{event_id}", response_model=FallEventDetail)
async def get_event_detail(event_id: str, db=Depends(get_db_pool), _=Depends(verify_jwt)):
    async with db.execute("SELECT * FROM fall_events WHERE id = ?", (event_id,)) as cur:
        row = await cur.fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Event not found")
    d = dict(row)
    if isinstance(d.get("snapshot"), str):
        d["snapshot"] = json.loads(d["snapshot"])
    return d


# ── CONFIRM / REJECT ───────────────────────────────────────────
@router.patch("/{event_id}", summary="Xác nhận hoặc từ chối sự kiện")
async def confirm_event(event_id: str, confirmed: bool, db=Depends(get_db_pool), _=Depends(verify_jwt)):
    await db.execute("UPDATE fall_events SET confirmed = ? WHERE id = ?", (confirmed, event_id))
    await db.commit()
    async with db.execute("SELECT changes()") as cur:
        changes = (await cur.fetchone())[0]
    if changes == 0:
        raise HTTPException(status_code=404, detail="Event not found")

    # Broadcast cập nhật trạng thái qua WS
    await events_manager.broadcast({"type": "EVENT_UPDATED", "id": event_id, "confirmed": confirmed})
    return {"message": "Event updated successfully"}
