import os
import uuid
import shutil
from pathlib import Path
from typing import List

from fastapi import FastAPI, UploadFile, File, HTTPException
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel

from langchain_community.document_loaders import PyPDFLoader
from langchain.text_splitter import RecursiveCharacterTextSplitter
import requests
from langchain_core.embeddings import Embeddings
from langchain_community.vectorstores import FAISS
from groq import Groq

app = FastAPI(title="PDF RAG Chat API")

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_methods=["*"],
    allow_headers=["*"],
)

UPLOAD_DIR = Path("uploads")
UPLOAD_DIR.mkdir(exist_ok=True)

HF_TOKEN   = os.getenv("HF_TOKEN", "")
GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
GROQ_MODEL = "llama-3.3-70b-versatile"   # free tier, blazing fast

groq_client = Groq(api_key=GROQ_API_KEY)

# In-memory session store: session_id -> {retriever, history, filename, page_count}
sessions = {}


class ChatRequest(BaseModel):
    session_id: str
    question: str


class ChatResponse(BaseModel):
    answer: str
    sources: List[str]


class HFEmbeddings(Embeddings):
    """Custom embeddings using the correct HF Inference API endpoint."""
    def __init__(self, token: str):
        self.token = token
        self.url = "https://router.huggingface.co/hf-inference/models/sentence-transformers/all-MiniLM-L6-v2/pipeline/feature-extraction"

    def _embed(self, texts: list) -> list:
        resp = requests.post(
            self.url,
            headers={"Authorization": f"Bearer {self.token}"},
            json={"inputs": texts},
            timeout=30,
        )
        resp.raise_for_status()
        return resp.json()

    def embed_documents(self, texts: list) -> list:
        return self._embed(texts)

    def embed_query(self, text: str) -> list:
        return self._embed([text])[0]


def build_retriever(pdf_path: str):
    loader = PyPDFLoader(pdf_path)
    docs = loader.load()

    splitter = RecursiveCharacterTextSplitter(chunk_size=800, chunk_overlap=100)
    chunks = splitter.split_documents(docs)

    embeddings = HFEmbeddings(token=HF_TOKEN)

    vectorstore = FAISS.from_documents(chunks, embeddings)
    retriever = vectorstore.as_retriever(search_kwargs={"k": 4})
    return retriever, len(docs)

def call_groq(question: str, context: str, history: list) -> str:
    system_prompt = (
        "You are a helpful assistant that answers questions strictly based on the provided document context. "
        "If the answer isn't in the context, say so clearly. Be concise and accurate."
    )

    messages = [{"role": "system", "content": system_prompt}]

    # Include last 4 turns of history to stay within token budget
    for turn in history[-4:]:
        messages.append({"role": "user",      "content": turn["question"]})
        messages.append({"role": "assistant", "content": turn["answer"]})

    messages.append({
        "role": "user",
        "content": f"Context from document:\n{context}\n\nQuestion: {question}"
    })

    response = groq_client.chat.completions.create(
        model=GROQ_MODEL,
        messages=messages,
        max_tokens=512,
        temperature=0.3,
    )
    return response.choices[0].message.content.strip()


@app.post("/upload")
async def upload_pdf(file: UploadFile = File(...)):
    if not file.filename.endswith(".pdf"):
        raise HTTPException(status_code=400, detail="Only PDF files are supported.")

    session_id = str(uuid.uuid4())
    save_path = UPLOAD_DIR / f"{session_id}.pdf"

    with open(save_path, "wb") as f:
        shutil.copyfileobj(file.file, f)

    try:
        retriever, page_count = build_retriever(str(save_path))
    except Exception as e:
        save_path.unlink(missing_ok=True)
        raise HTTPException(status_code=500, detail=f"Failed to process PDF: {str(e)}")

    sessions[session_id] = {
        "retriever": retriever,
        "history": [],
        "filename": file.filename,
        "page_count": page_count,
    }

    return {
        "session_id": session_id,
        "filename": file.filename,
        "page_count": page_count,
        "message": "PDF processed successfully. You can now chat!"
    }


@app.post("/chat", response_model=ChatResponse)
async def chat(req: ChatRequest):
    session = sessions.get(req.session_id)
    if not session:
        raise HTTPException(status_code=404, detail="Session not found. Please upload a PDF first.")

    try:
        docs = session["retriever"].invoke(req.question)
        context = "\n\n".join(d.page_content for d in docs)
        answer = call_groq(req.question, context, session["history"])
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"LLM error: {str(e)}")

    session["history"].append({"question": req.question, "answer": answer})

    sources = list({
        f"Page {doc.metadata.get('page', '?') + 1}"
        for doc in docs
    })

    return ChatResponse(answer=answer, sources=sources)


@app.delete("/session/{session_id}")
async def delete_session(session_id: str):
    if session_id in sessions:
        del sessions[session_id]
        pdf_path = UPLOAD_DIR / f"{session_id}.pdf"
        pdf_path.unlink(missing_ok=True)
    return {"message": "Session cleared."}


@app.get("/health")
async def health():
    return {"status": "ok"}
