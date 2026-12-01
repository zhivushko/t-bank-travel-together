from pathlib import Path

from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles

from app.routers import auth, balances, expenses, files, health, notifications, plan_events, trips

app = FastAPI(title="T-Travel Together API", version="1.0.0")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

UPLOAD_DIR = Path(__file__).resolve().parent.parent / "uploads"
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)
app.mount("/static/uploads", StaticFiles(directory=UPLOAD_DIR), name="uploads")


@app.get("/")
def health_check():
    return {"status": "ok"}


app.include_router(health.router, prefix="/api/v1")
app.include_router(auth.router, prefix="/api/v1")
app.include_router(files.router, prefix="/api/v1")
app.include_router(trips.router, prefix="/api/v1")
app.include_router(plan_events.router, prefix="/api/v1")
app.include_router(expenses.router, prefix="/api/v1")
app.include_router(balances.router, prefix="/api/v1")
app.include_router(notifications.router, prefix="/api/v1")
