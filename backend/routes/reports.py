"""routes/reports.py - Reports (by subject / student / monthly) + Excel export."""
import io
from datetime import date
from fastapi import APIRouter, Depends
from fastapi.responses import StreamingResponse
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from sqlalchemy import func
from sqlalchemy.orm import Session
from database import get_db
from models import Attendance, Student, Subject
from auth import current_teacher
from routes.stats import (subject_report, student_report, lecture_counts,
                          attended_counts, pct)

router = APIRouter(prefix="/api/reports", tags=["Reports"])


@router.get("/by-subject")
def by_subject(month: str = None, t=Depends(current_teacher), db: Session = Depends(get_db)):
    return subject_report(db, month)


@router.get("/by-student")
def by_student(subject_id: int = None, month: str = None, t=Depends(current_teacher),
               db: Session = Depends(get_db)):
    return student_report(db, subject_id, month)


@router.get("/monthly")
def monthly(year: int = None, t=Depends(current_teacher), db: Session = Depends(get_db)):
    year = year or date.today().year
    total_students = db.query(func.count(Student.id)).scalar() or 0
    names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    out = []
    for m in range(1, 13):
        key = f"{year}-{m:02d}"
        lect = sum(lecture_counts(db, key).values())
        present = sum(attended_counts(db, month=key).values())
        out.append({"month": names[m - 1], "key": key, "lectures": lect, "present": present,
                    "percentage": pct(present, lect * total_students)})
    return out


def _records(db, subject_id=None, month=None, student_id=None, limit=1000):
    q = (db.query(Attendance, Student, Subject)
         .join(Student, Attendance.student_id == Student.id)
         .join(Subject, Attendance.subject_id == Subject.id))
    if subject_id:
        q = q.filter(Attendance.subject_id == subject_id)
    if student_id:
        q = q.filter(Attendance.student_id == student_id)
    if month:
        q = q.filter(func.strftime("%Y-%m", Attendance.date) == month)
    return [{"student": s.name, "roll_number": s.roll_number, "department": s.department,
             "subject": sub.name, "code": sub.code, "date": a.date.isoformat(),
             "time": a.timestamp.strftime("%I:%M:%S %p"), "status": a.status}
            for a, s, sub in q.order_by(Attendance.timestamp.desc()).limit(limit).all()]


@router.get("/records")
def records(subject_id: int = None, month: str = None, student_id: int = None,
            t=Depends(current_teacher), db: Session = Depends(get_db)):
    return _records(db, subject_id, month, student_id)


def _sheet(wb, title, headers, rows, first=False):
    ws = wb.active if first else wb.create_sheet()
    ws.title = title
    ws.append(headers)
    for c in ws[1]:
        c.font = Font(bold=True, color="FFFFFF")
        c.fill = PatternFill("solid", fgColor="F97316")
        c.alignment = Alignment(horizontal="center")
    for r in rows:
        ws.append(r)
    for col in ws.columns:
        ws.column_dimensions[col[0].column_letter].width = max(14, max(len(str(c.value or "")) for c in col) + 2)


@router.get("/export")
def export_excel(subject_id: int = None, month: str = None, t=Depends(current_teacher),
                 db: Session = Depends(get_db)):
    """Excel workbook: Subject Summary, Student Summary, Attendance Records."""
    wb = Workbook()
    _sheet(wb, "By Subject", ["Subject", "Code", "Lectures", "Total Present", "Students", "Attendance %"],
           [[r["name"], r["code"], r["lectures"], r["present"], r["total_students"], r["percentage"]]
            for r in subject_report(db, month)], first=True)
    _sheet(wb, "By Student", ["Name", "Roll Number", "Department", "Attended", "Lectures", "Attendance %"],
           [[r["name"], r["roll_number"], r["department"], r["attended"], r["lectures"], r["percentage"]]
            for r in student_report(db, subject_id, month)])
    _sheet(wb, "Records", ["Student", "Roll Number", "Department", "Subject", "Code", "Date", "Time", "Status"],
           [[r["student"], r["roll_number"], r["department"], r["subject"], r["code"], r["date"], r["time"], r["status"]]
            for r in _records(db, subject_id, month)])
    buf = io.BytesIO(); wb.save(buf); buf.seek(0)
    fname = f"attendance_report_{month or 'all'}.xlsx"
    return StreamingResponse(buf, media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                             headers={"Content-Disposition": f'attachment; filename="{fname}"'})
