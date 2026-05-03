"""
Router quản lý danh bạ khẩn cấp (Emergency Contacts).
CRUD đầy đủ — yêu cầu JWT.
"""
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from database import get_db_pool
from auth import verify_jwt

router = APIRouter()


class ContactCreate(BaseModel):
    name: str
    phone: str           # E.164: +84xxxxxxxxx
    sms_enabled: bool = True
    call_enabled: bool = True


class ContactUpdate(BaseModel):
    name: str | None = None
    phone: str | None = None
    sms_enabled: bool | None = None
    call_enabled: bool | None = None


@router.get("/", summary="Lấy danh sách liên hệ khẩn cấp")
async def list_contacts(db=Depends(get_db_pool), _=Depends(verify_jwt)):
    async with db.execute(
        "SELECT id, name, phone, sms_enabled, call_enabled, created_at FROM emergency_contacts ORDER BY id"
    ) as cur:
        rows = await cur.fetchall()
    return [dict(r) for r in rows]


@router.post("/", status_code=201, summary="Thêm liên hệ khẩn cấp")
async def create_contact(contact: ContactCreate, db=Depends(get_db_pool), _=Depends(verify_jwt)):
    try:
        await db.execute(
            "INSERT INTO emergency_contacts (name, phone, sms_enabled, call_enabled) VALUES (?, ?, ?, ?)",
            (contact.name, contact.phone, int(contact.sms_enabled), int(contact.call_enabled))
        )
        await db.commit()
    except Exception:
        raise HTTPException(status_code=409, detail="Số điện thoại đã tồn tại")
    async with db.execute("SELECT last_insert_rowid() AS id") as cur:
        row = await cur.fetchone()
    return {"id": row["id"], "message": "Contact added"}


@router.patch("/{contact_id}", summary="Cập nhật liên hệ khẩn cấp")
async def update_contact(contact_id: int, data: ContactUpdate, db=Depends(get_db_pool), _=Depends(verify_jwt)):
    fields, values = [], []
    if data.name is not None:
        fields.append("name = ?"); values.append(data.name)
    if data.phone is not None:
        fields.append("phone = ?"); values.append(data.phone)
    if data.sms_enabled is not None:
        fields.append("sms_enabled = ?"); values.append(int(data.sms_enabled))
    if data.call_enabled is not None:
        fields.append("call_enabled = ?"); values.append(int(data.call_enabled))
    if not fields:
        raise HTTPException(status_code=400, detail="No fields to update")
    values.append(contact_id)
    await db.execute(f"UPDATE emergency_contacts SET {', '.join(fields)} WHERE id = ?", values)
    await db.commit()
    return {"message": "Updated"}


@router.delete("/{contact_id}", summary="Xóa liên hệ khẩn cấp")
async def delete_contact(contact_id: int, db=Depends(get_db_pool), _=Depends(verify_jwt)):
    await db.execute("DELETE FROM emergency_contacts WHERE id = ?", (contact_id,))
    await db.commit()
    return {"message": "Deleted"}
