"""routes/subjects.py - Subject CRUD (teacher) + list (everyone)."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from database import get_db
from models import Subject, Attendance, QRSession, Note
from auth import current_any, current_teacher
from routes.stats import lecture_counts
import schemas

router = APIRouter(prefix="/api/subjects", tags=["Subjects"])


def _dict(s, lect):
    return {"id": s.id, "name": s.name, "code": s.code, "department": s.department or "",
            "teacher_name": s.teacher.name if s.teacher else "", "lectures": lect.get(s.id, 0),
            "geofence_enabled": bool(s.geofence_enabled), "geofence_latitude": s.geofence_latitude,
            "geofence_longitude": s.geofence_longitude, "geofence_radius_m": s.geofence_radius_m}


@router.get("")
def list_subjects(ctx=Depends(current_any), db: Session = Depends(get_db)):
    lect = lecture_counts(db)
    return [_dict(s, lect) for s in db.query(Subject).order_by(Subject.name).all()]


@router.post("")
def add_subject(data: schemas.SubjectIn, t=Depends(current_teacher), db: Session = Depends(get_db)):
    if db.query(Subject).filter(Subject.code.ilike(data.code.strip())).first():
        raise HTTPException(409, "Subject code already exists")
    s = Subject(name=data.name.strip(), code=data.code.strip().upper(),
                department=data.department.strip(), teacher_id=t.id)
    db.add(s); db.commit(); db.refresh(s)
    return _dict(s, {})


@router.put("/{subject_id}")
def edit_subject(subject_id: int, data: schemas.SubjectIn, t=Depends(current_teacher),
                 db: Session = Depends(get_db)):
    s = db.get(Subject, subject_id)
    if not s:
        raise HTTPException(404, "Subject not found")
    clash = db.query(Subject).filter(Subject.code.ilike(data.code.strip()), Subject.id != subject_id).first()
    if clash:
        raise HTTPException(409, "Subject code already exists")
    s.name, s.code, s.department = data.name.strip(), data.code.strip().upper(), data.department.strip()
    db.commit()
    return _dict(s, lecture_counts(db))


@router.delete("/{subject_id}")
def delete_subject(subject_id: int, t=Depends(current_teacher), db: Session = Depends(get_db)):
    s = db.get(Subject, subject_id)
    if not s:
        raise HTTPException(404, "Subject not found")
    db.query(Attendance).filter(Attendance.subject_id == subject_id).delete()
    db.query(QRSession).filter(QRSession.subject_id == subject_id).delete()
    db.query(Note).filter(Note.subject_id == subject_id).delete()
    db.delete(s); db.commit()
    return {"message": "Subject deleted"}

@router.put("/{subject_id}/geofence")
def set_geofence(subject_id: int, data: schemas.GeofenceIn, t=Depends(current_teacher), db: Session = Depends(get_db)):
    s = db.get(Subject, subject_id)
    if not s: raise HTTPException(404, "Subject not found")
    if data.enabled and (data.latitude is None or data.longitude is None or data.radius_m is None):
        raise HTTPException(400, "Latitude, longitude and radius are required to enable geofencing")
    s.geofence_enabled = data.enabled
    s.geofence_latitude = data.latitude if data.enabled else None
    s.geofence_longitude = data.longitude if data.enabled else None
    s.geofence_radius_m = data.radius_m if data.enabled else None
    db.commit(); return _dict(s, lecture_counts(db))
