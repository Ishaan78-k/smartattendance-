"""
main.py - SmartAttend FastAPI application entry point.

Run (from the backend folder):
    pip install -r requirements.txt
    uvicorn main:app --reload --host 0.0.0.0 --port 8000
Then open:  http://localhost:8000      (frontend is served by this app)
API docs:   http://localhost:8000/docs
"""
import os
from contextlib import asynccontextmanager
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from sqlalchemy import inspect, text

from database import Base, engine, SessionLocal, BASE_DIR
from models import Teacher, Student, Subject, TimetableEntry
from auth import hash_password
from routes import (
    auth_routes,
    subjects,
    students,
    attendance,
    notes,
    notices,
    reports,
    dashboard,
    classsage,
    timetable,
)


def seed_demo_data():
    """Create default accounts and sample timetable the first time the app runs."""
    db = SessionLocal()
    try:
        if db.query(Teacher).count() == 0:
            t = Teacher(
                name="Admin Teacher",
                email="admin@smartattend.com",
                password_hash=hash_password("change-me-now-123"),
                department="Computer Science",
            )
            db.add(t)
            db.commit()
            db.refresh(t)
            for name, code in [
                ("Data Structures", "CS201"),
                ("Database Management", "CS202"),
                ("Web Technologies", "CS203"),
            ]:
                db.add(Subject(name=name, code=code, department="Computer Science", teacher_id=t.id))
            db.commit()

        if db.query(Student).count() == 0:
            db.add(
                Student(
                    name="Demo Student",
                    roll_number="STU001",
                    email="student@smartattend.com",
                    department="Computer Science",
                    password_hash=hash_password("change-me-now-456"),
                )
            )
            db.commit()

        if db.query(TimetableEntry).count() == 0:
            subs = db.query(Subject).order_by(Subject.id).all()
            if subs:
                slots = [
                    (0, "09:00 AM", "10:00 AM", "Room 301"),
                    (1, "10:15 AM", "11:15 AM", "Lab 2"),
                    (2, "11:30 AM", "12:30 PM", "Room 304"),
                    (3, "09:00 AM", "10:00 AM", "Room 301"),
                    (4, "02:00 PM", "03:00 PM", "Lab 1"),
                ]
                for day_idx, st, en, rm in slots:
                    sub = subs[day_idx % len(subs)]
                    db.add(
                        TimetableEntry(
                            day_of_week=day_idx,
                            subject_id=sub.id,
                            start_time=st,
                            end_time=en,
                            room=rm,
                        )
                    )
                db.commit()
    finally:
        db.close()


@asynccontextmanager
async def lifespan(app: FastAPI):
    Base.metadata.create_all(bind=engine)
    additions = {
        "subjects": [
            ("geofence_enabled", "BOOLEAN DEFAULT 0"),
            ("geofence_latitude", "FLOAT"),
            ("geofence_longitude", "FLOAT"),
            ("geofence_radius_m", "INTEGER"),
        ],
        "qr_sessions": [("expires_at", "DATETIME")],
        "attendance": [
            ("source", "VARCHAR(20) DEFAULT 'qr'"),
            ("latitude", "FLOAT"),
            ("longitude", "FLOAT"),
            ("accuracy_m", "FLOAT"),
            ("distance_m", "FLOAT"),
        ],
        "notes": [("extracted_text", "TEXT")],
    }
    with engine.begin() as conn:
        inspector = inspect(conn)
        for table, cols in additions.items():
            existing = {c["name"] for c in inspector.get_columns(table)}
            for name, ddl in cols:
                if name not in existing:
                    conn.execute(text(f"ALTER TABLE {table} ADD COLUMN {name} {ddl}"))
    seed_demo_data()
    yield


app = FastAPI(title="SmartAttend API", version="1.0.0", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=["*"], allow_methods=["*"], allow_headers=["*"])

for r in (auth_routes, subjects, students, attendance, notes, notices, reports, dashboard, classsage, timetable):
    app.include_router(r.router)

FRONTEND_DIR = os.path.join(os.path.dirname(BASE_DIR), "frontend")
if os.path.isdir(FRONTEND_DIR):
    app.mount("/", StaticFiles(directory=FRONTEND_DIR, html=True), name="frontend")