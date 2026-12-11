"""routes/dashboard.py - Dashboard data for teacher and student."""
from datetime import date, timedelta, datetime
from fastapi import APIRouter, Depends
from sqlalchemy import func
from sqlalchemy.orm import Session
from database import get_db
from models import Student, Subject, Attendance, Notice
from auth import current_teacher, current_student
from ml_engine import predict_student_risk
from routes.stats import subject_report, lecture_counts, attended_counts, pct
from routes.reports import _records

router = APIRouter(prefix="/api/dashboard", tags=["Dashboard"])


@router.get("/teacher")
def teacher_dashboard(t=Depends(current_teacher), db: Session = Depends(get_db)):
    total_students = db.query(func.count(Student.id)).scalar() or 0
    total_subjects = db.query(func.count(Subject.id)).scalar() or 0
    today = date.today()
    today_count = db.query(func.count(Attendance.id)).filter(Attendance.date == today).scalar() or 0
    lect = sum(lecture_counts(db).values())
    present = sum(attended_counts(db).values())
    last7 = []
    for i in range(6, -1, -1):
        d = today - timedelta(days=i)
        n = db.query(func.count(Attendance.id)).filter(Attendance.date == d).scalar() or 0
        last7.append({"label": d.strftime("%a %d"), "count": n})
    return {
        "total_students": total_students,
        "total_subjects": total_subjects,
        "today_attendance": today_count,
        "attendance_percentage": pct(present, lect * total_students),
        "by_subject": subject_report(db),
        "last_7_days": last7,
        "recent": _records(db, limit=8),
    }


@router.get("/student")
def student_dashboard(s=Depends(current_student), db: Session = Depends(get_db)):
    lect = lecture_counts(db)
    att = attended_counts(db, student_id=s.id)
    subjects, tl, ta = [], 0, 0
    for sub in db.query(Subject).order_by(Subject.name).all():
        l, a = lect.get(sub.id, 0), att.get((s.id, sub.id), 0)
        tl += l
        ta += a
        subjects.append({
            "subject_id": sub.id,
            "name": sub.name,
            "code": sub.code,
            "lectures": l,
            "attended": a,
            "percentage": pct(a, l),
        })
    today_marked = db.query(Attendance).filter(
        Attendance.student_id == s.id, Attendance.date == date.today()
    ).count()
    week_ago = datetime.now() - timedelta(days=7)
    new_notices = db.query(func.count(Notice.id)).filter(Notice.created_at >= week_ago).scalar() or 0
    recent = db.query(Notice).order_by(Notice.created_at.desc()).limit(3).all()
    return {
        "overall_percentage": pct(ta, tl),
        "subjects_enrolled": len(subjects),
        "today_status": f"Present in {today_marked}" if today_marked else "Not marked",
        "today_marked": today_marked,
        "new_notices": new_notices,
        "subjects": subjects,
        "risk_prediction": predict_student_risk(s.id, db),
        "recent_notices": [
            {"id": n.id, "title": n.title, "category": n.category, "created_at": n.created_at.isoformat()}
            for n in recent
        ],
    }