"""routes/auth_routes.py - Login, profile, password management."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func
from sqlalchemy.orm import Session
from database import get_db
from models import Teacher, Student
from auth import (verify_password, hash_password, create_access_token,
                  user_to_dict, current_any)
import schemas

router = APIRouter(prefix="/api/auth", tags=["Auth"])


@router.post("/login")
def login(data: schemas.LoginRequest, db: Session = Depends(get_db)):
    """Role based login: the selected role decides which table is checked."""
    model = Teacher if data.role == "teacher" else Student
    user = db.query(model).filter(func.lower(model.email) == data.email.strip().lower()).first()
    if not user or not verify_password(data.password, user.password_hash):
        raise HTTPException(401, "Invalid email or password")
    return {"access_token": create_access_token(data.role, user.id),
            "token_type": "bearer", "role": data.role,
            "user": user_to_dict(data.role, user)}


@router.post("/forgot-password")
def forgot_password(data: schemas.ForgotPasswordRequest):
    """UI-only flow: never reveals whether the email exists."""
    return {"message": "If that email is registered, a reset link has been sent. "
                       "Please contact your administrator if you do not receive it."}


@router.get("/me")
def me(ctx=Depends(current_any)):
    role, user = ctx
    return user_to_dict(role, user)


@router.put("/me")
def update_me(data: schemas.ProfileUpdate, ctx=Depends(current_any), db: Session = Depends(get_db)):
    role, user = ctx
    if data.name is not None and data.name.strip():
        user.name = data.name.strip()
    if data.phone is not None:
        user.phone = data.phone.strip()
    if data.department is not None:
        user.department = data.department.strip()
    db.commit()
    return user_to_dict(role, user)


@router.put("/change-password")
def change_password(data: schemas.PasswordChange, ctx=Depends(current_any), db: Session = Depends(get_db)):
    _, user = ctx
    if not verify_password(data.current_password, user.password_hash):
        raise HTTPException(400, "Current password is incorrect")
    user.password_hash = hash_password(data.new_password)
    db.commit()
    return {"message": "Password updated"}
