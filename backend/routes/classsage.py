"""routes/classsage.py - ClassSage Pro (NLP Intent, Entity Resolution, RAG PDF Q&A, Timetable & Risk)."""
from fastapi import APIRouter, Depends
from sqlalchemy.orm import Session

from auth import current_student
from database import get_db
from ml_engine import (
    answer_from_notes,
    classify_intent,
    predict_student_risk,
    resolve_subject,
    resolve_target_weekday,
    search_note_pdfs,
)
from models import Note, Notice, Subject, TimetableEntry
from routes.stats import attended_counts, lecture_counts, pct
import schemas

router = APIRouter(prefix="/api/classsage", tags=["ClassSage"])


def _attendance_reply(student, db: Session, subject: Subject | None) -> str:
    lectures = lecture_counts(db)
    attended = attended_counts(db, student_id=student.id)

    if subject is not None:
        l = lectures.get(subject.id, 0)
        a = attended.get((student.id, subject.id), 0)
        p = pct(a, l)
        needed = max(0, 3 * l - 4 * a)
        extra = (
            f"Attend the next {needed} lecture(s) to reach 75%."
            if p < 75 and l > 0
            else "You are above 75% in this subject."
        )
        return f"{subject.name} ({subject.code}): {a}/{l} attended ({p}%).\n{extra}"

    subjects = db.query(Subject).order_by(Subject.name).all()
    if not subjects:
        return "No subjects are enrolled yet."

    rows = []
    total_l = total_a = 0
    for sub in subjects:
        l = lectures.get(sub.id, 0)
        a = attended.get((student.id, sub.id), 0)
        total_l += l
        total_a += a
        rows.append(f"- {sub.name} ({sub.code}): {a}/{l} ({pct(a, l)}%)")

    risk = predict_student_risk(student.id, db)
    rows.append(f"\nOverall: {total_a}/{total_l} attended ({pct(total_a, total_l)}%)")
    rows.append(f"ML Risk Prediction: {risk['risk_level']} ({risk['risk_probability']}% risk)")
    if risk["classes_needed_for_75"] > 0:
        rows.append(
            f"Tip: Attend the next {risk['classes_needed_for_75']} consecutive lectures to reach 75%."
        )
    return "\n".join(rows)


@router.post("/chat")
def chat(data: schemas.ChatRequest, s=Depends(current_student), db: Session = Depends(get_db)):
    msg = data.message.strip()
    subjects = db.query(Subject).order_by(Subject.name).all()
    notes = db.query(Note).order_by(Note.uploaded_at.desc()).all()

    intent, confidence = classify_intent(msg)
    subject = resolve_subject(msg, subjects)

    if intent == "subjects_list":
        answer = (
            "Your subjects:\n" + "\n".join(f"- {x.name} ({x.code})" for x in subjects)
            if subjects
            else "No subjects are available yet."
        )
        return {
            "assistant": "ClassSage",
            "intent": intent,
            "confidence": round(confidence, 2),
            "answer": answer,
            "attachments": [],
            "sources": [],
        }

    if intent == "attendance_query":
        return {
            "assistant": "ClassSage",
            "intent": intent,
            "confidence": round(confidence, 2),
            "answer": _attendance_reply(s, db, subject),
            "attachments": [],
            "sources": [],
        }

    if intent == "timetable_query":
        day_idx, day_label = resolve_target_weekday(msg)
        q = db.query(TimetableEntry).filter(TimetableEntry.day_of_week == day_idx)
        if subject is not None:
            q = q.filter(TimetableEntry.subject_id == subject.id)
        slots = q.order_by(TimetableEntry.start_time).all()

        if not slots:
            answer = f"No lectures scheduled for {day_label}."
        else:
            lines = [f"Schedule for {day_label}:"]
            for slot in slots:
                sub_name = slot.subject.name if slot.subject else "Subject"
                sub_code = f" ({slot.subject.code})" if slot.subject else ""
                room = f" · {slot.room}" if slot.room else ""
                lines.append(f"- {slot.start_time} - {slot.end_time}: {sub_name}{sub_code}{room}")
            answer = "\n".join(lines)

        return {
            "assistant": "ClassSage",
            "intent": intent,
            "confidence": round(confidence, 2),
            "answer": answer,
            "attachments": [],
            "sources": [],
        }

    if intent == "notices_query":
        rows = db.query(Notice).order_by(Notice.created_at.desc()).limit(10).all()
        answer = (
            "\n".join(f"- {n.title} [{n.category}]: {n.content}" for n in rows)
            if rows
            else "There are no notices yet."
        )
        return {
            "assistant": "ClassSage",
            "intent": intent,
            "confidence": round(confidence, 2),
            "answer": answer,
            "attachments": [],
            "sources": [],
        }

    if intent == "notes_pdf":
        matched = search_note_pdfs(msg, notes, subject)
        if not matched:
            scope = f" for {subject.name}" if subject else ""
            return {
                "assistant": "ClassSage",
                "intent": intent,
                "confidence": round(confidence, 2),
                "answer": f"No matching PDF notes found{scope}.",
                "attachments": [],
                "sources": [],
            }

        attachments = [
            {
                "id": n.id,
                "title": n.title,
                "filename": n.filename,
                "subject_name": n.subject.name if n.subject else "",
                "size": n.size,
            }
            for n in matched
        ]
        lines = ["Here are the matching notes PDFs (tap to open):"]
        for n in matched:
            lines.append(f"- {n.title} ({n.subject.name if n.subject else ''})")
        return {
            "assistant": "ClassSage",
            "intent": intent,
            "confidence": round(confidence, 2),
            "answer": "\n".join(lines),
            "attachments": attachments,
            "sources": [],
        }

    qa_answer, sources, method = answer_from_notes(msg, notes, subject)
    if qa_answer:
        return {
            "assistant": "ClassSage",
            "intent": "notes_qa",
            "confidence": round(confidence, 2),
            "answer": qa_answer,
            "attachments": [],
            "sources": sources,
            "note": method,
        }

    return {
        "assistant": "ClassSage",
        "intent": "fallback",
        "confidence": round(confidence, 2),
        "answer": (
            "I could not find an answer in the uploaded notes. Try asking:\n"
            "- 'Tell me my AI attendance' or 'Show all subject attendance'\n"
            "- 'Give me Unit 2 AI notes'\n"
            "- 'What is tomorrow's lecture and time?'\n"
            "- Any question from your uploaded PDFs (e.g. 'What is normalization?')"
        ),
        "attachments": [],
        "sources": [],
    }