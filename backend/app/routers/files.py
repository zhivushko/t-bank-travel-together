from datetime import datetime, timezone
from pathlib import Path
import uuid

from fastapi import APIRouter, Depends, File, HTTPException, Request, UploadFile, status

from app.dto import FileUploadResponse
from app.models import User
from app.security import get_current_user

router = APIRouter(prefix="/files", tags=["Files"])

BASE_DIR = Path(__file__).resolve().parent.parent.parent
UPLOAD_DIR = BASE_DIR / "uploads"
UPLOAD_DIR.mkdir(parents=True, exist_ok=True)


@router.post("/upload", response_model=FileUploadResponse, status_code=status.HTTP_201_CREATED)
async def upload_file(
    request: Request,
    file: UploadFile = File(...),
    _: User = Depends(get_current_user),
):
    if not file.filename:
        raise HTTPException(status_code=status.HTTP_400_BAD_REQUEST, detail="Файл не выбран")

    ext = Path(file.filename).suffix.lower() or ".bin"
    filename = f"{uuid.uuid4().hex}{ext}"
    dest = UPLOAD_DIR / filename

    content = await file.read()
    dest.write_bytes(content)

    base_url = str(request.base_url).rstrip("/")
    return FileUploadResponse(
        url=f"{base_url}/static/uploads/{filename}",
        uploaded_at=datetime.now(timezone.utc),
    )
