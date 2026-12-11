"""routes/timetable.py - Weekly lecture timetable endpoints."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from database import get_db
from models import TimetableEntry, Subject
from auth import current_any, current_teacher
import schemas

router = APIRouter(prefix="/api/timetable", tags=["Timetable"])

DAYS = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]


def _dict(t: TimetableEntry):
    return {
        "id": t.id,
        "day_of_week": t.day_of_week,
        "day_name": DAYS[t.day_of_week] if 0 <= t.day_of_week < 7 else "",
        "subject_id": t.subject_id,
        "subject_name": t.subject.name if t.subject else "",
        "subject_code": t.subject.code if t.subject else "",
        "start_time": t.start_time,
        "end_time": t.end_time,
        "room": t.room or "",
    }


@router.get("")
def list_timetable(day_of_week: int = None, ctx=Depends(current_any), db: Session = Depends(get_db)):
    q = db.query(TimetableEntry)
    if day_of_week is not None:
        q = q.filter(TimetableEntry.day_of_week == day_of_week)
    rows = q.order_by(TimetableEntry.day_of_week, TimetableEntry.start_time).all()
    return [_dict(r) for r in rows]


@router.post("")
def add_slot(data: schemas.TimetableIn, t=Depends(current_teacher), db: Session = Depends(get_db)):
    if not db.get(Subject, data.subject_id):
        raise HTTPException(404, "Subject not found")
    row = TimetableEntry(
        day_of_week=data.day_of_week,
        subject_id=data.subject_id,
        start_time=data.start_time.strip(),
        end_time=data.end_time.strip(),
        room=data.room.strip(),
    )
    db.add(row)
    db.commit()
    db.refresh(row)
    return _dict(row)


@router.delete("/{slot_id}")
def delete_slot(slot_id: int, t=Depends(current_teacher), db: Session = Depends(get_db)):
    row = db.get(TimetableEntry, slot_id)
    if not row:
        raise HTTPException(404, "Timetable entry not found")
    db.delete(row)
    db.commit()
    return {"message": "Timetable entry deleted"}