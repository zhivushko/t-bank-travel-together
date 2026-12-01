from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import text
from sqlalchemy.ext.asyncio import AsyncSession

from app.database import get_db

router = APIRouter(prefix="/health", tags=["Health"])


@router.get("/db")
async def check_db_connection(db: AsyncSession = Depends(get_db)):
    try:
        # Отправляем простейший SQL-запрос в PostgreSQL
        await db.execute(text("SELECT 1"))
        await db.execute(text("SELECT COUNT(*) FROM users")) #на всякий проверил

        return {"status": "ok", "database": "connected"}
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"DB error: {e}")