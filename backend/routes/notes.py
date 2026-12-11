"""Teacher PDF upload plus indexed text for ClassSage."""
import os, uuid
from fastapi import APIRouter, Depends, HTTPException, UploadFile, File, Form
from fastapi.responses import FileResponse
from sqlalchemy.orm import Session
from database import get_db, BASE_DIR
from models import Note, Subject
from auth import current_any, current_teacher
router = APIRouter(prefix="/api/notes", tags=["Notes"])
UPLOAD_DIR=os.path.join(BASE_DIR,"uploads","notes"); os.makedirs(UPLOAD_DIR,exist_ok=True)
MAX_SIZE=10*1024*1024

def _dict(n):
    return {"id":n.id,"title":n.title,"subject_id":n.subject_id,"subject_name":n.subject.name if n.subject else "","filename":n.filename,"size":n.size,"uploaded_at":n.uploaded_at.isoformat(),"uploaded_by":n.teacher.name if n.teacher else "","indexed":bool(n.extracted_text)}

def extract_pdf_text(content: bytes) -> str:
    try:
        from pypdf import PdfReader
        import io
        pages=[]
        for page in PdfReader(io.BytesIO(content)).pages:
            pages.append(page.extract_text() or "")
        return "\n\n".join(pages)[:2_000_000]
    except Exception:
        return ""

@router.get("")
def list_notes(subject_id:int=None, ctx=Depends(current_any), db:Session=Depends(get_db)):
    q=db.query(Note)
    if subject_id: q=q.filter(Note.subject_id==subject_id)
    return [_dict(n) for n in q.order_by(Note.uploaded_at.desc()).all()]

@router.post("")
async def upload_note(title:str=Form(...), subject_id:int=Form(...), file:UploadFile=File(...), t=Depends(current_teacher), db:Session=Depends(get_db)):
    if not db.get(Subject,subject_id): raise HTTPException(404,"Subject not found")
    if not file.filename.lower().endswith(".pdf"): raise HTTPException(400,"Only PDF files are allowed")
    content=await file.read()
    if not content.startswith(b"%PDF"): raise HTTPException(400,"File is not a valid PDF")
    if len(content)>MAX_SIZE: raise HTTPException(400,"File too large (max 10 MB)")
    stored=f"{uuid.uuid4().hex}.pdf"
    with open(os.path.join(UPLOAD_DIR,stored),"wb") as f: f.write(content)
    n=Note(title=title.strip(),subject_id=subject_id,filename=os.path.basename(file.filename),filepath=stored,size=len(content),extracted_text=extract_pdf_text(content),teacher_id=t.id)
    db.add(n); db.commit(); db.refresh(n); return _dict(n)

@router.get("/{note_id}/download")
def download_note(note_id:int,ctx=Depends(current_any),db:Session=Depends(get_db)):
    n=db.get(Note,note_id); path=os.path.join(UPLOAD_DIR,n.filepath) if n else None
    if not n or not os.path.exists(path): raise HTTPException(404,"File not found")
    return FileResponse(path,media_type="application/pdf",filename=n.filename)

@router.delete("/{note_id}")
def delete_note(note_id:int,t=Depends(current_teacher),db:Session=Depends(get_db)):
    n=db.get(Note,note_id)
    if not n: raise HTTPException(404,"Note not found")
    try: os.remove(os.path.join(UPLOAD_DIR,n.filepath))
    except OSError: pass
    db.delete(n); db.commit(); return {"message":"Note deleted"}
