"""
auth.py - Password hashing, JWT creation/verification and role-based access.
JWT subject format:  "<role>:<user_id>"   e.g. "teacher:1"
"""
import os
from datetime import datetime, timedelta
from fastapi import Depends, HTTPException
from fastapi.security import HTTPBearer, HTTPAuthorizationCredentials
from jose import jwt, JWTError
from passlib.context import CryptContext
from sqlalchemy.orm import Session

from database import get_db
from models import Teacher, Student

SECRET_KEY = os.getenv("SECRET_KEY", "change-this-secret-key-in-production")
ALGORITHM = "HS256"
TOKEN_EXPIRE_HOURS = 12

pwd_context = CryptContext(schemes=["pbkdf2_sha256"], deprecated="auto")
bearer = HTTPBearer(auto_error=False)


def hash_password(password: str) -> str:
    return pwd_context.hash(password)


def verify_password(plain: str, hashed: str) -> bool:
    return pwd_context.verify(plain, hashed)


def create_access_token(role: str, user_id: int) -> str:
    payload = {"sub": f"{role}:{user_id}",
               "exp": datetime.utcnow() + timedelta(hours=TOKEN_EXPIRE_HOURS)}
    return jwt.encode(payload, SECRET_KEY, algorithm=ALGORITHM)


def user_to_dict(role: str, u) -> dict:
    data = {"id": u.id, "role": role, "name": u.name, "email": u.email,
            "department": u.department or "", "phone": u.phone or ""}
    if role == "student":
        data["roll_number"] = u.roll_number
    return data


def _decode(creds: HTTPAuthorizationCredentials, db: Session):
    if not creds:
        raise HTTPException(401, "Not authenticated")
    try:
        payload = jwt.decode(creds.credentials, SECRET_KEY, algorithms=[ALGORITHM])
        role, uid = payload["sub"].split(":")
    except (JWTError, KeyError, ValueError):
        raise HTTPException(401, "Invalid or expired token")
    model = Teacher if role == "teacher" else Student
    user = db.get(model, int(uid))
    if not user:
        raise HTTPException(401, "User no longer exists")
    return role, user


def current_any(creds=Depends(bearer), db: Session = Depends(get_db)):
    """Any logged-in user. Returns (role, user)."""
    return _decode(creds, db)


def current_teacher(creds=Depends(bearer), db: Session = Depends(get_db)) -> Teacher:
    """RBAC: only teachers/admins."""
    role, user = _decode(creds, db)
    if role != "teacher":
        raise HTTPException(403, "Teacher access required")
    return user


def current_student(creds=Depends(bearer), db: Session = Depends(get_db)) -> Student:
    """RBAC: only students."""
    role, user = _decode(creds, db)
    if role != "student":
        raise HTTPException(403, "Student access required")
    return user
