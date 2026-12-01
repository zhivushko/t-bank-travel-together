from fastapi import APIRouter
from app.dto import LoginRequest, AuthResponse, UserUpdateRequest, UserDto
from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession
from app.database import get_db
from app.security import create_access_token, get_current_user
from app.models import User

router = APIRouter(tags=["Auth"])

@router.post("/auth/login", response_model=AuthResponse)
async def login(login: LoginRequest, db: AsyncSession = Depends(get_db)):
    result = await db.execute(select(User).where(User.phone== login.phone))

    user = result.scalar_one_or_none()
    is_new = False

    if not user:
        is_new = True
        user = User(phone = login.phone, name = login.name or "Путешественник")
        db.add(user)
        await db.commit()
        await db.refresh(user)

    token = create_access_token(user.id)

    return AuthResponse(access_token=token, is_new_user=is_new, user=user)

@router.get("/users/me", response_model=UserDto)
async def get_me(current_user: User = Depends(get_current_user)):
    return UserDto(id=current_user.id, 
                   phone=current_user.phone,
                   name=current_user.name,
                   avatar_url=current_user.avatar_url,
                   created_at=current_user.created_at)

@router.patch("/users/me", response_model=UserDto)
async def patch_me(update: UserUpdateRequest, 
                   current_user: User = Depends(get_current_user),
                   db: AsyncSession = Depends(get_db)):
    if update.name:
        current_user.name = update.name
    if update.avatar_url:
        current_user.avatar_url = update.avatar_url

    await db.commit()
    await db.refresh(current_user)
    
    return current_user

    