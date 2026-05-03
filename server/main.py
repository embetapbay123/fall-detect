from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from database import connect_db, disconnect_db

from routers import events, devices, ws, auth, contacts

app = FastAPI(title="Fall Detection System API", version="2.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

@app.on_event("startup")
async def startup_event():
    await connect_db()

@app.on_event("shutdown")
async def shutdown_event():
    await disconnect_db()

app.include_router(auth.router,     prefix="/auth",                tags=["auth"])
app.include_router(events.router,   prefix="/events",              tags=["events"])
app.include_router(devices.router,  prefix="/devices",             tags=["devices"])
app.include_router(contacts.router, prefix="/emergency-contacts",  tags=["emergency"])
app.include_router(ws.router,       prefix="/ws",                  tags=["websocket"])

@app.get("/health", tags=["health"])
async def health_check():
    return {"status": "healthy", "version": "2.0.0"}
