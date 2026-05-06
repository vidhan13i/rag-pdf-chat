# DocMind — PDF RAG Chat

Chat with any PDF using **Llama 3.3 70B via Groq** (free, ~500ms responses), **FAISS** vector search, and **LangChain**.

## Stack

| Layer | Tech |
|---|---|
| LLM | `llama-3.3-70b-versatile` via Groq API (**free**, ~500ms) |
| Embeddings | `all-MiniLM-L6-v2` via HF Inference API (free, no local download) |
| Vector DB | FAISS (in-memory) |
| RAG | LangChain retriever + direct Groq SDK |
| Backend | FastAPI + Uvicorn |
| Frontend | React 18 + React Markdown + Nginx |
| Deployment | Docker Compose · runs on **t3.micro** |

---

## Quick Start

### 1. Get free API keys

- **HuggingFace**: [huggingface.co/settings/tokens](https://huggingface.co/settings/tokens) → New token → Read
- **Groq**: [console.groq.com/keys](https://console.groq.com/keys) → Create API Key (free, no CC needed)

### 2. Configure

```bash
cp .env.example .env
# Edit .env — paste both keys
```

### 3. Run

```bash
docker compose up --build
# → open http://localhost
```

---

## Deploy to EC2 t3.micro

See **[DEPLOY_EC2.md](./DEPLOY_EC2.md)** for the full step-by-step guide including swap setup, Docker install, and domain/HTTPS instructions.

---

## How It Works

```
PDF Upload
   │
   ▼
PyPDFLoader → RecursiveCharacterTextSplitter (800 chars, 100 overlap)
   │
   ▼
HF Inference API Embeddings (all-MiniLM-L6-v2)  ← no local model
   │
   ▼
FAISS VectorStore (in-memory, ~5MB per 100-page PDF)
   │
   ▼
User Question → Top-4 chunks retrieved → Groq (Llama 3.3 70B) → Answer + Source Pages
```

Nothing heavy runs on your server. All inference is API calls.

---

## Free Tier Limits

| Service | Free Limit |
|---|---|
| Groq Llama 3.3 70B | 500K tokens/day, 14,400/min |
| HuggingFace Inference API | ~300 req/day (embeddings only) |

