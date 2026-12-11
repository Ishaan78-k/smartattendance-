"""Attendance with persistent QR sessions and server-side geofencing."""
import math, secrets
from datetime import datetime, date
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import func
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session
from database import get_db
from models import QRSession, Attendance, Subject, Student
from auth import current_teacher, current_student
from routes.stats import lecture_counts, attended_counts, pct
import schemas
router = APIRouter(prefix="/api/attendance", tags=["Attendance"])
QR_PREFIX = "SMARTATTEND:"
MAX_LOCATION_ACCURACY_M = 100.0

def haversine(lat1, lon1, lat2, lon2):
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp, dl = math.radians(lat2-lat1), math.radians(lon2-lon1)
    a = math.sin(dp/2)**2 + math.cos(p1)*math.cos(p2)*math.sin(dl/2)**2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(1-a))

def _subject_allowed(subject, data):
    if not subject.geofence_enabled:
        return None
    if subject.geofence_latitude is None or subject.geofence_longitude is None or not subject.geofence_radius_m:
        raise HTTPException(409, "Teacher geofence is incomplete")
    if data.latitude is None or data.longitude is None:
        raise HTTPException(403, "Location is required for this attendance area")
    if data.accuracy_m is not None and data.accuracy_m > MAX_LOCATION_ACCURACY_M:
        raise HTTPException(403, "GPS accuracy is too low. Move outdoors and try again")
    distance = haversine(subject.geofence_latitude, subject.geofence_longitude, data.latitude, data.longitude)
    if distance > subject.geofence_radius_m:
        raise HTTPException(403, f"Outside attendance area ({round(distance)}m away; radius {subject.geofence_radius_m}m)")
    return distance

@router.post("/qr/generate")
def generate_qr(data: schemas.QRGenerateRequest, t=Depends(current_teacher), db: Session = Depends(get_db)):
    subject = db.get(Subject, data.subject_id)
    if not subject: raise HTTPException(404, "Subject not found")
    db.query(QRSession).filter(QRSession.subject_id == subject.id, QRSession.is_active == True).update({"is_active": False})  # noqa
    s = QRSession(token=secrets.token_urlsafe(24), subject_id=subject.id, teacher_id=t.id, created_at=datetime.now(), expires_at=None, is_active=True)
    db.add(s); db.commit(); db.refresh(s)
    return {"session_id": s.id, "token": s.token, "qr_data": QR_PREFIX+s.token, "subject": subject.name, "subject_code": subject.code, "is_active": True, "geofence_enabled": bool(subject.geofence_enabled)}

@router.post("/qr/{session_id}/disable")
def disable_qr(session_id: int, t=Depends(current_teacher), db: Session = Depends(get_db)):
    s = db.get(QRSession, session_id)
    if not s or s.teacher_id != t.id: raise HTTPException(404, "Attendance session not found")
    s.is_active = False; db.commit()
    return {"message": "Attendance session disabled", "session_id": s.id}

@router.post("/scan")
def scan_qr(data: schemas.ScanRequest, student=Depends(current_student), db: Session = Depends(get_db)):
    token = data.token.strip()
    if token.startswith(QR_PREFIX): token = token[len(QR_PREFIX):]
    session = db.query(QRSession).filter(QRSession.token == token).first()
    if not session or not session.is_active: raise HTTPException(400, "Attendance is disabled by the teacher")
    subject = db.get(Subject, session.subject_id)
    distance = _subject_allowed(subject, data)
    lecture_date = session.created_at.date()
    if db.query(Attendance).filter(Attendance.student_id == student.id, Attendance.subject_id == session.subject_id, Attendance.date == lecture_date).first():
        raise HTTPException(409, "Attendance already marked for this subject today")
    rec = Attendance(student_id=student.id, subject_id=session.subject_id, session_id=session.id, date=lecture_date, timestamp=datetime.now(), status="Present", source="qr", latitude=data.latitude, longitude=data.longitude, accuracy_m=data.accuracy_m, distance_m=distance)
    db.add(rec)
    try: db.commit()
    except IntegrityError:
        db.rollback(); raise HTTPException(409, "Attendance already marked for this subject today")
    return {"message": "Attendance marked successfully", "subject": subject.name, "timestamp": rec.timestamp.isoformat(), "distance_m": distance, "geofence_checked": bool(subject.geofence_enabled)}

@router.get("/subject/{subject_id}/today")
def today_for_subject(subject_id: int, t=Depends(current_teacher), db: Session = Depends(get_db)):
    rows = db.query(Attendance, Student).join(Student, Attendance.student_id == Student.id).filter(Attendance.subject_id == subject_id, Attendance.date == date.today()).order_by(Attendance.timestamp.desc()).all()
    total = db.query(func.count(Student.id)).scalar() or 0
    return {"count": len(rows), "total_students": total, "students": [{"name": s.name, "roll_number": s.roll_number, "time": a.timestamp.strftime("%I:%M:%S %p"), "source": a.source, "distance_m": a.distance_m} for a,s in rows]}

@router.get("/my")
def my_history(subject_id: int = None, student=Depends(current_student), db: Session = Depends(get_db)):
    lq = db.query(QRSession.subject_id, func.date(QRSession.created_at)).filter(QRSession.is_active == True).distinct()
    if subject_id: lq = lq.filter(QRSession.subject_id == subject_id)
    present = {(a.subject_id, a.date.isoformat()): a for a in db.query(Attendance).filter(Attendance.student_id == student.id).all()}
    names = {s.id:s for s in db.query(Subject).all()}; rows=[]
    for sid,d in lq.all():
        rec=present.get((sid,d)); rows.append({"subject_id":sid,"subject":names[sid].name if sid in names else "?","code":names[sid].code if sid in names else "","date":d,"status":"Present" if rec else "Absent","timestamp":rec.timestamp.isoformat() if rec else None})
    rows.sort(key=lambda r:r["date"], reverse=True); return rows

@router.get("/my/summary")
def my_summary(student=Depends(current_student), db: Session = Depends(get_db)):
    lect=lecture_counts(db); att=attended_counts(db, student_id=student.id); subjects=[]; tl=ta=0
    for s in db.query(Subject).order_by(Subject.name).all():
        l,a=lect.get(s.id,0),att.get((student.id,s.id),0); tl+=l; ta+=a; subjects.append({"subject_id":s.id,"name":s.name,"code":s.code,"lectures":l,"attended":a,"percentage":pct(a,l)})
    return {"overall_percentage":pct(ta,tl),"total_lectures":tl,"attended":ta,"subjects":subjects}
