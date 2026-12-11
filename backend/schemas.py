"""Validated request bodies."""
from typing import Optional, Literal
from pydantic import BaseModel, Field

Role = Literal["student", "teacher"]


class LoginRequest(BaseModel):
    email: str
    password: str
    role: Role


class ForgotPasswordRequest(BaseModel):
    email: str
    role: Role = "student"


class ProfileUpdate(BaseModel):
    name: Optional[str] = None
    phone: Optional[str] = None
    department: Optional[str] = None


class PasswordChange(BaseModel):
    current_password: str
    new_password: str = Field(min_length=10)


class SubjectIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)
    code: str = Field(min_length=1, max_length=30)
    department: str = ""


class GeofenceIn(BaseModel):
    enabled: bool = False
    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)
    radius_m: Optional[int] = Field(default=None, ge=25, le=10000)


class StudentIn(BaseModel):
    name: str = Field(min_length=1)
    roll_number: str = Field(min_length=1)
    email: str = Field(min_length=3)
    department: str = ""
    phone: Optional[str] = ""
    password: Optional[str] = None


class StudentUpdate(BaseModel):
    name: Optional[str] = None
    roll_number: Optional[str] = None
    email: Optional[str] = None
    department: Optional[str] = None
    phone: Optional[str] = None


class NoticeIn(BaseModel):
    title: str = Field(min_length=1)
    content: str = Field(min_length=1)
    category: str = "General"


class QRGenerateRequest(BaseModel):
    subject_id: int = Field(gt=0)


class ScanRequest(BaseModel):
    token: str = Field(min_length=8, max_length=160)
    latitude: Optional[float] = Field(default=None, ge=-90, le=90)
    longitude: Optional[float] = Field(default=None, ge=-180, le=180)
    accuracy_m: Optional[float] = Field(default=None, ge=0, le=100000)


class ChatRequest(BaseModel):
    message: str = Field(min_length=1, max_length=1000)


class TimetableIn(BaseModel):
    day_of_week: int = Field(ge=0, le=6)  # 0=Monday .. 6=Sunday
    subject_id: int = Field(gt=0)
    start_time: str = Field(min_length=1, max_length=20)
    end_time: str = Field(min_length=1, max_length=20)
    room: str = ""