"""routes/students.py - Student management + Excel bulk import (teacher only)."""
import io
import openpyxl
from fastapi import APIRouter, Depends, HTTPException, UploadFile, File
from fastapi.responses import StreamingResponse
from sqlalchemy import func
from sqlalchemy.orm import Session
from database import get_db
from models import Student, Attendance
from auth import current_teacher, hash_password
from routes.stats import lecture_counts, attended_counts, pct
import schemas

router = APIRouter(prefix="/api/students", tags=["Students"])


@router.get("")
def list_students(t=Depends(current_teacher), db: Session = Depends(get_db)):
    total_lect = sum(lecture_counts(db).values())
    per = {}
    for (stu, _), n in attended_counts(db).items():
        per[stu] = per.get(stu, 0) + n
    return [{"id": s.id, "name": s.name, "roll_number": s.roll_number, "email": s.email,
             "department": s.department or "", "phone": s.phone or "",
             "attendance_percentage": pct(per.get(s.id, 0), total_lect)}
            for s in db.query(Student).order_by(Student.name).all()]


@router.get("/template")
def download_template(t=Depends(current_teacher)):
    """Blank Excel template with the required column headers."""
    wb = openpyxl.Workbook(); ws = wb.active; ws.title = "Students"
    ws.append(["Student Name", "Roll Number", "Email", "Department"])
    ws.append(["Aarav Sharma", "CS2024001", "aarav@example.com", "Computer Science"])
    buf = io.BytesIO(); wb.save(buf); buf.seek(0)
    return StreamingResponse(buf, media_type="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
                             headers={"Content-Disposition": 'attachment; filename="students_template.xlsx"'})


@router.post("/upload-excel")
async def upload_excel(file: UploadFile = File(...), t=Depends(current_teacher), db: Session = Depends(get_db)):
    """Columns: Student Name, Roll Number, Email, Department. Password defaults to roll number."""
    if not file.filename.lower().endswith((".xlsx", ".xlsm")):
        raise HTTPException(400, "Please upload an .xlsx Excel file")
    try:
        wb = openpyxl.load_workbook(io.BytesIO(await file.read()), data_only=True)
    except Exception:
        raise HTTPException(400, "Could not read the Excel file")
    rows = list(wb.active.iter_rows(values_only=True))
    if not rows:
        raise HTTPException(400, "The file is empty")
    header = [str(c or "").strip().lower() for c in rows[0]]

    def col(*names):
        for n in names:
            if n in header:
                return header.index(n)
        return None

    i_name, i_roll = col("student name", "name"), col("roll number", "roll no", "roll")
    i_email, i_dep = col("email", "email id"), col("department", "dept")
    if None in (i_name, i_roll, i_email):
        raise HTTPException(400, "Required columns: Student Name, Roll Number, Email, Department")

    def cell(v):
        if isinstance(v, float) and v.is_integer():
            v = int(v)
        return str(v).strip() if v is not None else ""

    rolls = {r.lower() for (r,) in db.query(Student.roll_number).all()}
    emails = {e.lower() for (e,) in db.query(Student.email).all()}
    inserted, skipped = 0, []
    for n, row in enumerate(rows[1:], start=2):
        name, roll, email = cell(row[i_name]), cell(row[i_roll]), cell(row[i_email])
        dep = cell(row[i_dep]) if i_dep is not None else ""
        if not (name and roll and email):
            if any(row):
                skipped.append(f"Row {n}: missing name/roll/email")
            continue
        if roll.lower() in rolls or email.lower() in emails:
            skipped.append(f"Row {n}: {roll} already exists"); continue
        db.add(Student(name=name, roll_number=roll, email=email, department=dep,
                       password_hash=hash_password(roll)))
        rolls.add(roll.lower()); emails.add(email.lower()); inserted += 1
    db.commit()
    return {"inserted": inserted, "skipped": len(skipped), "details": skipped[:20]}


@router.post("")
def add_student(data: schemas.StudentIn, t=Depends(current_teacher), db: Session = Depends(get_db)):
    if db.query(Student).filter(func.lower(Student.roll_number) == data.roll_number.strip().lower()).first():
        raise HTTPException(409, "Roll number already exists")
    if db.query(Student).filter(func.lower(Student.email) == data.email.strip().lower()).first():
        raise HTTPException(409, "Email already exists")
    s = Student(name=data.name.strip(), roll_number=data.roll_number.strip(), email=data.email.strip(),
                department=data.department.strip(), phone=(data.phone or "").strip(),
                password_hash=hash_password(data.password or data.roll_number.strip()))
    db.add(s); db.commit(); db.refresh(s)
    return {"id": s.id, "message": "Student added"}


@router.put("/{student_id}")
def edit_student(student_id: int, data: schemas.StudentUpdate, t=Depends(current_teacher),
                 db: Session = Depends(get_db)):
    s = db.get(Student, student_id)
    if not s:
        raise HTTPException(404, "Student not found")
    for field in ("name", "roll_number", "email", "department", "phone"):
        val = getattr(data, field)
        if val is not None and val.strip():
            if field in ("roll_number", "email"):
                col = getattr(Student, field)
                if db.query(Student).filter(func.lower(col) == val.strip().lower(), Student.id != student_id).first():
                    raise HTTPException(409, f"{field.replace('_', ' ').title()} already exists")
            setattr(s, field, val.strip())
    db.commit()
    return {"message": "Student updated"}


@router.delete("/{student_id}")
def delete_student(student_id: int, t=Depends(current_teacher), db: Session = Depends(get_db)):
    s = db.get(Student, student_id)
    if not s:
        raise HTTPException(404, "Student not found")
    db.query(Attendance).filter(Attendance.student_id == student_id).delete()
    db.delete(s); db.commit()
    return {"message": "Student deleted"}
