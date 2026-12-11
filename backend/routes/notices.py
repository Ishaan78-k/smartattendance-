"""routes/notices.py - Notices: create/delete (teacher), read (everyone)."""
from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy.orm import Session
from database import get_db
from models import Notice
from auth import current_any, current_teacher
import schemas

router = APIRouter(prefix="/api/notices", tags=["Notices"])
CATEGORIES = {"General", "Exam", "Holiday", "Event"}


def _dict(n):
    return {"id": n.id, "title": n.title, "content": n.content, "category": n.category,
            "created_at": n.created_at.isoformat(), "posted_by": n.teacher.name if n.teacher else ""}


@router.get("")
def list_notices(ctx=Depends(current_any), db: Session = Depends(get_db)):
    return [_dict(n) for n in db.query(Notice).order_by(Notice.created_at.desc()).all()]


@router.post("")
def create_notice(data: schemas.NoticeIn, t=Depends(current_teacher), db: Session = Depends(get_db)):
    cat = data.category if data.category in CATEGORIES else "General"
    n = Notice(title=data.title.strip(), content=data.content.strip(), category=cat, teacher_id=t.id)
    db.add(n); db.commit(); db.refresh(n)
    return _dict(n)


@router.delete("/{notice_id}")
def delete_notice(notice_id: int, t=Depends(current_teacher), db: Session = Depends(get_db)):
    n = db.get(Notice, notice_id)
    if not n:
        raise HTTPException(404, "Notice not found")
    db.delete(n); db.commit()
    return {"message": "Notice deleted"}
