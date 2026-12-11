"""
routes/stats.py - Shared attendance calculation helpers.

Definition: a "lecture" = one distinct (subject, calendar date) on which the
teacher generated at least one QR code. Regenerating the QR on the same day
does NOT create an extra lecture, so percentages stay fair.
"""
from collections import defaultdict
from sqlalchemy import func, distinct
from models import QRSession, Attendance, Student, Subject


def lecture_counts(db, month=None, subject_id=None):
    """{subject_id: number_of_lectures}. month format: 'YYYY-MM'."""
    q = db.query(QRSession.subject_id,
                 func.count(distinct(func.date(QRSession.created_at))))
    if month:
        q = q.filter(func.strftime("%Y-%m", QRSession.created_at) == month)
    if subject_id:
        q = q.filter(QRSession.subject_id == subject_id)
    return {sid: n for sid, n in q.group_by(QRSession.subject_id).all()}


def attended_counts(db, student_id=None, month=None, subject_id=None):
    """{(student_id, subject_id): days_present}."""
    q = db.query(Attendance.student_id, Attendance.subject_id, func.count(Attendance.id))
    if student_id:
        q = q.filter(Attendance.student_id == student_id)
    if subject_id:
        q = q.filter(Attendance.subject_id == subject_id)
    if month:
        q = q.filter(func.strftime("%Y-%m", Attendance.date) == month)
    return {(a, b): n for a, b, n in q.group_by(Attendance.student_id, Attendance.subject_id).all()}


def pct(part, whole):
    return round(min(100, part * 100 / whole), 1) if whole else 0


def subject_report(db, month=None):
    total_students = db.query(func.count(Student.id)).scalar() or 0
    lect = lecture_counts(db, month)
    present = defaultdict(int)
    for (_, sub), n in attended_counts(db, month=month).items():
        present[sub] += n
    out = []
    for s in db.query(Subject).order_by(Subject.name).all():
        l, p = lect.get(s.id, 0), present.get(s.id, 0)
        out.append({"subject_id": s.id, "name": s.name, "code": s.code,
                    "lectures": l, "present": p, "total_students": total_students,
                    "percentage": pct(p, l * total_students)})
    return out


def student_report(db, subject_id=None, month=None):
    lect = lecture_counts(db, month, subject_id)
    total_lect = sum(lect.values())
    att = attended_counts(db, month=month, subject_id=subject_id)
    per_student = defaultdict(int)
    for (stu, _), n in att.items():
        per_student[stu] += n
    out = []
    for st in db.query(Student).order_by(Student.name).all():
        a = per_student.get(st.id, 0)
        out.append({"student_id": st.id, "name": st.name, "roll_number": st.roll_number,
                    "department": st.department, "attended": a, "lectures": total_lect,
                    "percentage": pct(a, total_lect)})
    return out
