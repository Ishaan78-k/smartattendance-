"""ml_engine.py - NLP Intent Classifier, RAG PDF Q&A, and ML Attendance Risk Predictor."""
import os
import re
from datetime import date, timedelta
from difflib import SequenceMatcher
from typing import Optional

import numpy as np
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics.pairwise import cosine_similarity
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import StandardScaler

from models import Attendance, Note, QRSession, Subject

# ---------------------------------------------------------------------------
# 1. NLP Intent Classifier (TF-IDF + LogisticRegression)
# ---------------------------------------------------------------------------
_INTENT_SAMPLES = [
    ("show my attendance", "attendance_query"),
    ("tell me my ai attendance", "attendance_query"),
    ("what is my dbms attendance percentage", "attendance_query"),
    ("all subject attendance", "attendance_query"),
    ("how many lectures did i attend", "attendance_query"),
    ("am i below 75 percent", "attendance_query"),
    ("check attendance status for data structures", "attendance_query"),
    ("show all subjects attendance report", "attendance_query"),
    ("give me unit 2 ai notes", "notes_pdf"),
    ("send unit 1 dbms pdf", "notes_pdf"),
    ("download notes for web technologies", "notes_pdf"),
    ("share pdf notes of machine learning", "notes_pdf"),
    ("i need unit 3 notes pdf", "notes_pdf"),
    ("find notes document for ds", "notes_pdf"),
    ("get me lecture notes pdf", "notes_pdf"),
    ("what is tomorrow lecture and time", "timetable_query"),
    ("tomorrow timetable and schedule", "timetable_query"),
    ("which classes do i have tomorrow", "timetable_query"),
    ("what is today lecture timing", "timetable_query"),
    ("show monday timetable", "timetable_query"),
    ("when is my next class and room", "timetable_query"),
    ("schedule for friday", "timetable_query"),
    ("show notices", "notices_query"),
    ("any new announcements", "notices_query"),
    ("latest exam notice", "notices_query"),
    ("holiday announcement", "notices_query"),
    ("show all my subjects", "subjects_list"),
    ("list my enrolled subjects", "subjects_list"),
    ("what subjects are there", "subjects_list"),
    ("what is artificial intelligence", "notes_qa"),
    ("what is ai", "notes_qa"),
    ("explain normalization in dbms", "notes_qa"),
    ("define supervised learning from notes", "notes_qa"),
    ("difference between sql and nosql", "notes_qa"),
    ("how does binary search work", "notes_qa"),
    ("explain acid properties", "notes_qa"),
    ("what is overfitting in machine learning", "notes_qa"),
]

_INTENT_PIPELINE = Pipeline([
    ("tfidf", TfidfVectorizer(ngram_range=(1, 2), lowercase=True, sublinear_tf=True)),
    ("clf", LogisticRegression(C=3.0, max_iter=500)),
])
_INTENT_PIPELINE.fit(
    [text for text, _ in _INTENT_SAMPLES],
    [label for _, label in _INTENT_SAMPLES],
)

_DAYS = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]


def classify_intent(message: str) -> tuple[str, float]:
    """Predict user intent using ML classifier + high-confidence structural signals."""
    low = message.lower().strip()

    if any(w in low for w in ("tomorrow", "tommorow", "tomorow", "timetable", "schedule")) or (
        any(d in low for d in _DAYS)
        and any(w in low for w in ("lecture", "class", "time", "timing", "period", "room"))
    ):
        return "timetable_query", 0.98

    if ("lecture" in low or "class" in low) and any(
        w in low for w in ("time", "timing", "when", "tomorrow", "today")
    ):
        return "timetable_query", 0.95

    if any(
        w in low
        for w in ("attendance", "attendence", "attended", "present", "absent", "percentage", "shortage")
    ):
        return "attendance_query", 0.97

    if any(w in low for w in ("notice", "notices", "announcement")):
        return "notices_query", 0.96

    if re.search(r"\b(pdf|notes|note|material|slides)\b", low) or re.search(r"\bunit\s*\d+\b", low):
        if not re.match(r"^(what|why|how|define|explain|difference)\b", low):
            return "notes_pdf", 0.95

    probs = _INTENT_PIPELINE.predict_proba([low])[0]
    classes = _INTENT_PIPELINE.classes_
    best_idx = int(np.argmax(probs))
    return str(classes[best_idx]), float(probs[best_idx])


# ---------------------------------------------------------------------------
# 2. NLP Subject Entity & Unit Extractor (Acronyms + Fuzzy Matching)
# ---------------------------------------------------------------------------
_COMMON_ALIASES = {
    "ai": ["artificial intelligence"],
    "ml": ["machine learning"],
    "dbms": ["database management", "database management system", "database"],
    "dms": ["database management", "database management system"],
    "ds": ["data structures", "data structure", "data science"],
    "dsa": ["data structures", "data structures and algorithms"],
    "wt": ["web technologies", "web technology"],
    "os": ["operating system", "operating systems"],
    "cn": ["computer networks", "computer network"],
    "se": ["software engineering"],
}


def resolve_subject(message: str, subjects: list[Subject]) -> Optional[Subject]:
    """Match a subject by exact name, code, acronym (e.g. AI/DBMS), or fuzzy similarity."""
    low = message.lower()
    tokens = set(re.findall(r"[a-z0-9]+", low))

    if re.search(r"\ball\s+(my\s+)?subjects?\b", low) or "every subject" in low:
        return None

    best_sub = None
    best_score = 0.0

    for sub in subjects:
        name_low = sub.name.lower()
        code_low = sub.code.lower()
        words = [w for w in re.findall(r"[a-z0-9]+", name_low) if len(w) > 1]
        acronym = "".join(w[0] for w in words)

        if code_low in tokens or name_low in low:
            return sub

        if acronym and acronym in tokens:
            return sub

        for tok in tokens:
            for target in _COMMON_ALIASES.get(tok, []):
                if target in name_low or name_low in target:
                    return sub

        overlap = sum(1 for w in words if w in tokens)
        if overlap > 0:
            score = overlap / len(words)
            if score > best_score:
                best_score = score
                best_sub = sub

        for tok in tokens:
            if len(tok) >= 4:
                for w in words:
                    sim = SequenceMatcher(None, tok, w).ratio()
                    if sim >= 0.80 and sim > best_score:
                        best_score = sim
                        best_sub = sub

    return best_sub if best_score >= 0.5 else None


def extract_unit_number(message: str) -> Optional[str]:
    m = re.search(r"\b(?:unit|module|chapter|ch)\s*[-:#]?\s*(\d+)\b", message.lower())
    return m.group(1) if m else None


def resolve_target_weekday(message: str) -> tuple[int, str]:
    """Return (weekday_int 0..6, human label) for today, tomorrow, or named weekday."""
    low = message.lower()
    today = date.today()
    for idx, day_name in enumerate(_DAYS):
        if day_name in low:
            return idx, day_name.capitalize()
    if any(w in low for w in ("tomorrow", "tommorow", "tomorow")):
        tmw = today + timedelta(days=1)
        return tmw.weekday(), f"Tomorrow ({tmw.strftime('%A')})"
    if "today" in low:
        return today.weekday(), f"Today ({today.strftime('%A')})"
    tmw = today + timedelta(days=1)
    return tmw.weekday(), f"Tomorrow ({tmw.strftime('%A')})"


# ---------------------------------------------------------------------------
# 3. PDF Search & RAG Question Answering (TF-IDF + Cosine Similarity + Optional Gemini)
# ---------------------------------------------------------------------------
def search_note_pdfs(message: str, notes: list[Note], subject: Optional[Subject]) -> list[Note]:
    """Rank teacher-uploaded PDFs by subject, unit number, title, and TF-IDF similarity."""
    pool = [n for n in notes if n.subject_id == subject.id] if subject else list(notes)
    if not pool:
        return []

    unit = extract_unit_number(message)
    low_msg = message.lower()
    docs = [
        f"{n.title} {n.filename} {n.subject.name if n.subject else ''} {(n.extracted_text or '')[:3000]}"
        for n in pool
    ]

    try:
        vec = TfidfVectorizer(stop_words="english", ngram_range=(1, 2))
        mat = vec.fit_transform(docs + [low_msg])
        sims = cosine_similarity(mat[-1], mat[:-1]).flatten()
    except ValueError:
        sims = np.zeros(len(pool))

    ranked = []
    for i, n in enumerate(pool):
        score = float(sims[i])
        title_hay = f"{n.title} {n.filename}".lower()
        if unit:
            if (
                re.search(rf"\b(?:unit|module|ch|u)\s*[-_:#]?\s*0*{unit}\b", title_hay)
                or f"unit{unit}" in title_hay
            ):
                score += 1.5
            elif re.search(r"\b(?:unit|module)\s*\d+\b", title_hay):
                score -= 0.4
        if subject and n.subject_id == subject.id:
            score += 0.3
        ranked.append((score, n))

    ranked.sort(key=lambda x: (x[0], x[1].uploaded_at), reverse=True)
    matched = [n for sc, n in ranked if sc > 0.05]
    if not matched and subject:
        matched = [n for _, n in ranked]
    return matched[:3]


def _chunk_note(note: Note, chunk_size: int = 650, overlap: int = 120) -> list[dict]:
    raw = (note.extracted_text or "").strip()
    if not raw:
        return []
    text = re.sub(r"[ \t]+", " ", raw)
    chunks = []
    start = 0
    while start < len(text):
        end = min(len(text), start + chunk_size)
        part = text[start:end].strip()
        if len(part) >= 30:
            chunks.append({"note": note, "text": part})
        if end == len(text):
            break
        start += chunk_size - overlap
    return chunks


def _gemini_synthesize(question: str, contexts: list[str]) -> Optional[str]:
    api_key = os.getenv("GEMINI_API_KEY", "").strip()
    if not api_key:
        return None
    try:
        from google import genai
        client = genai.Client(api_key=api_key)
        joined = "\n\n---\n\n".join(contexts)
        prompt = (
            "You are ClassSage, a concise academic assistant. Answer the student's question "
            "using ONLY the provided teacher note excerpts. If the excerpts do not contain the "
            "answer, say so clearly.\n\n"
            f"Note excerpts:\n{joined}\n\nStudent question: {question}"
        )
        resp = client.models.generate_content(model="gemini-2.5-flash", contents=prompt)
        return (resp.text or "").strip() or None
    except Exception:
        return None


def answer_from_notes(
    question: str, notes: list[Note], subject: Optional[Subject]
) -> tuple[Optional[str], list[dict], str]:
    """Retrieve top PDF chunks with TF-IDF cosine similarity and synthesize/extract an answer."""
    pool = [n for n in notes if n.subject_id == subject.id] if subject else list(notes)
    chunks = []
    for n in pool:
        chunks.extend(_chunk_note(n))

    if not chunks:
        return None, [], ""

    try:
        vec = TfidfVectorizer(stop_words="english", ngram_range=(1, 2))
        mat = vec.fit_transform([c["text"] for c in chunks] + [question])
        sims = cosine_similarity(mat[-1], mat[:-1]).flatten()
    except ValueError:
        return None, [], ""

    top_indices = np.argsort(sims)[::-1][:4]
    top_chunks = [(float(sims[i]), chunks[i]) for i in top_indices if sims[i] > 0.06]
    if not top_chunks:
        return None, [], ""

    sources = []
    seen_ids = set()
    context_texts = []
    for _, item in top_chunks:
        n = item["note"]
        context_texts.append(f"[{n.title} - {n.subject.name if n.subject else ''}]: {item['text']}")
        if n.id not in seen_ids:
            seen_ids.add(n.id)
            sources.append({
                "id": n.id,
                "title": n.title,
                "subject": n.subject.name if n.subject else "",
                "filename": n.filename,
            })

    llm_answer = _gemini_synthesize(question, context_texts)
    if llm_answer:
        return llm_answer, sources, "RAG Answer (Gemini + TF-IDF PDF Retrieval)"

    sentences = []
    for _, item in top_chunks[:3]:
        for s in re.split(r"(?<=[.!?])\s+|\n+", item["text"]):
            s_clean = s.strip()
            if len(s_clean) >= 25:
                sentences.append(s_clean)

    if sentences:
        try:
            s_vec = TfidfVectorizer(stop_words="english", ngram_range=(1, 2))
            s_mat = s_vec.fit_transform(sentences + [question])
            s_sims = cosine_similarity(s_mat[-1], s_mat[:-1]).flatten()
            best_s_idx = np.argsort(s_sims)[::-1][:4]
            chosen = [sentences[i] for i in sorted(best_s_idx) if s_sims[i] > 0.04]
            if chosen:
                return " ".join(chosen), sources, "NLP Extractive QA (TF-IDF Cosine Retrieval)"
        except ValueError:
            pass

    return top_chunks[0][1]["text"], sources, "TF-IDF PDF Retrieval"


# ---------------------------------------------------------------------------
# 4. ML Attendance Risk Predictor (Feature Engineering + LogisticRegression)
# ---------------------------------------------------------------------------
def _build_risk_model() -> Pipeline:
    """Train a lightweight logistic regression model on attendance trajectory features."""
    rng = np.random.default_rng(42)
    X, y = [], []
    for _ in range(400):
        overall = rng.uniform(0.35, 1.0)
        trend = rng.uniform(-0.35, 0.25)
        recent = float(np.clip(overall + trend, 0.0, 1.0))
        missed = float(rng.integers(0, 18))
        projected = 0.65 * overall + 0.35 * recent - 0.008 * max(0.0, missed - 4)
        at_risk = 1 if projected < 0.75 else 0
        X.append([overall, recent, missed, trend])
        y.append(at_risk)

    model = Pipeline([
        ("scaler", StandardScaler()),
        ("clf", LogisticRegression(C=1.5)),
    ])
    model.fit(np.array(X), np.array(y))
    return model


_RISK_MODEL = _build_risk_model()


def predict_student_risk(student_id: int, db) -> dict:
    """Compute engineered features + ML risk prediction for a student."""
    today = date.today()
    week_ago = today - timedelta(days=7)

    sessions = db.query(QRSession).all()
    total_lectures = len({(q.subject_id, q.created_at.date()) for q in sessions})
    recent_lectures = len(
        {(q.subject_id, q.created_at.date()) for q in sessions if q.created_at.date() >= week_ago}
    )

    att_rows = db.query(Attendance).filter(Attendance.student_id == student_id).all()
    total_attended = len(att_rows)
    recent_attended = sum(1 for a in att_rows if a.date >= week_ago)

    if total_lectures == 0:
        return {
            "risk_level": "No Data",
            "risk_probability": 0.0,
            "classes_needed_for_75": 0,
            "features": {
                "overall_rate": 0.0,
                "recent_7d_rate": 0.0,
                "missed_count": 0,
                "trend_delta": 0.0,
            },
        }

    overall_rate = total_attended / total_lectures
    recent_rate = (recent_attended / recent_lectures) if recent_lectures > 0 else overall_rate
    missed = max(0, total_lectures - total_attended)
    trend = recent_rate - overall_rate

    features = np.array([[overall_rate, recent_rate, float(missed), trend]])
    risk_prob = float(_RISK_MODEL.predict_proba(features)[0][1]) * 100.0

    if risk_prob >= 60.0 or overall_rate < 0.70:
        level = "At Risk (<75%)"
    elif risk_prob >= 35.0 or overall_rate < 0.78:
        level = "Borderline"
    else:
        level = "Safe"

    needed = max(0, 3 * total_lectures - 4 * total_attended)

    return {
        "risk_level": level,
        "risk_probability": round(risk_prob, 1),
        "classes_needed_for_75": needed,
        "features": {
            "overall_rate": round(overall_rate * 100, 1),
            "recent_7d_rate": round(recent_rate * 100, 1),
            "missed_count": missed,
            "trend_delta": round(trend * 100, 1),
        },
    }