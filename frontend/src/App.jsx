import React, { useState, useRef, useEffect, useCallback } from "react";
import ReactMarkdown from "react-markdown";
import axios from "axios";
import "./App.css";

const API = process.env.REACT_APP_API_URL || "";

function UploadZone({ onUpload, isUploading }) {
  const [dragOver, setDragOver] = useState(false);
  const inputRef = useRef();

  const handleFile = useCallback(async (file) => {
    if (!file || !file.name.endsWith(".pdf")) {
      alert("Please upload a valid PDF file.");
      return;
    }
    onUpload(file);
  }, [onUpload]);

  const handleDrop = (e) => {
    e.preventDefault();
    setDragOver(false);
    const file = e.dataTransfer.files[0];
    handleFile(file);
  };

  return (
    <div className="upload-screen">
      <div className="upload-header">
        <div className="logo-mark">◈</div>
        <h1>DocMind</h1>
        <p className="tagline">Drop a PDF. Ask anything. Get answers.</p>
      </div>

      <div
        className={`drop-zone ${dragOver ? "drag-over" : ""} ${isUploading ? "uploading" : ""}`}
        onClick={() => !isUploading && inputRef.current.click()}
        onDragOver={(e) => { e.preventDefault(); setDragOver(true); }}
        onDragLeave={() => setDragOver(false)}
        onDrop={handleDrop}
      >
        <input
          ref={inputRef}
          type="file"
          accept=".pdf"
          style={{ display: "none" }}
          onChange={(e) => handleFile(e.target.files[0])}
        />
        {isUploading ? (
          <div className="upload-progress">
            <div className="spinner" />
            <span>Processing PDF…</span>
            <span className="sub-text">Chunking · Embedding · Indexing</span>
          </div>
        ) : (
          <div className="drop-content">
            <div className="drop-icon">⊕</div>
            <span className="drop-label">Click or drag a PDF here</span>
            <span className="drop-sub">Supports text-based PDFs up to any size</span>
          </div>
        )}
      </div>

      <div className="tech-stack">
        <span>Mistral 7B</span><span className="dot">·</span>
        <span>FAISS</span><span className="dot">·</span>
        <span>LangChain</span><span className="dot">·</span>
        <span>HuggingFace</span>
      </div>
    </div>
  );
}

function ChatBubble({ msg }) {
  const isUser = msg.role === "user";
  return (
    <div className={`bubble-wrap ${isUser ? "user-wrap" : "ai-wrap"}`}>
      <div className={`bubble ${isUser ? "user-bubble" : "ai-bubble"}`}>
        {isUser ? (
          <p>{msg.content}</p>
        ) : (
          <ReactMarkdown>{msg.content}</ReactMarkdown>
        )}
        {msg.sources && msg.sources.length > 0 && (
          <div className="sources">
            {msg.sources.map((s, i) => (
              <span key={i} className="source-tag">{s}</span>
            ))}
          </div>
        )}
      </div>
    </div>
  );
}

function ChatScreen({ sessionId, filename, pageCount, onReset }) {
  const [messages, setMessages] = useState([
    {
      role: "ai",
      content: `**${filename}** loaded — ${pageCount} pages indexed.\n\nAsk me anything about this document.`,
    }
  ]);
  const [input, setInput] = useState("");
  const [loading, setLoading] = useState(false);
  const bottomRef = useRef();
  const inputRef = useRef();

  useEffect(() => {
    bottomRef.current?.scrollIntoView({ behavior: "smooth" });
  }, [messages, loading]);

  const send = async () => {
    const q = input.trim();
    if (!q || loading) return;
    setInput("");
    setMessages(prev => [...prev, { role: "user", content: q }]);
    setLoading(true);

    try {
      const res = await axios.post(`${API}/chat`, {
        session_id: sessionId,
        question: q,
      });
      setMessages(prev => [
        ...prev,
        { role: "ai", content: res.data.answer, sources: res.data.sources }
      ]);
    } catch (err) {
      const detail = err.response?.data?.detail || "Something went wrong.";
      setMessages(prev => [
        ...prev,
        { role: "ai", content: `⚠️ Error: ${detail}`, sources: [] }
      ]);
    } finally {
      setLoading(false);
      inputRef.current?.focus();
    }
  };

  const handleKey = (e) => {
    if (e.key === "Enter" && !e.shiftKey) {
      e.preventDefault();
      send();
    }
  };

  const handleReset = async () => {
    try { await axios.delete(`${API}/session/${sessionId}`); } catch (_) {}
    onReset();
  };

  return (
    <div className="chat-screen">
      <header className="chat-header">
        <div className="header-left">
          <span className="logo-small">◈</span>
          <div className="doc-info">
            <span className="doc-name">{filename}</span>
            <span className="doc-meta">{pageCount} pages · RAG active</span>
          </div>
        </div>
        <button className="reset-btn" onClick={handleReset}>New PDF</button>
      </header>

      <div className="messages-area">
        {messages.map((m, i) => <ChatBubble key={i} msg={m} />)}
        {loading && (
          <div className="bubble-wrap ai-wrap">
            <div className="bubble ai-bubble thinking">
              <span className="dot-one">·</span>
              <span className="dot-two">·</span>
              <span className="dot-three">·</span>
            </div>
          </div>
        )}
        <div ref={bottomRef} />
      </div>

      <div className="input-bar">
        <textarea
          ref={inputRef}
          className="chat-input"
          value={input}
          onChange={(e) => setInput(e.target.value)}
          onKeyDown={handleKey}
          placeholder="Ask a question about your document…"
          rows={1}
          disabled={loading}
        />
        <button
          className={`send-btn ${loading ? "disabled" : ""}`}
          onClick={send}
          disabled={loading}
        >
          ↑
        </button>
      </div>
    </div>
  );
}

export default function App() {
  const [session, setSession] = useState(null);
  const [isUploading, setIsUploading] = useState(false);

  const handleUpload = async (file) => {
    setIsUploading(true);
    const formData = new FormData();
    formData.append("file", file);
    try {
      const res = await axios.post(`${API}/upload`, formData, {
        headers: { "Content-Type": "multipart/form-data" },
      });
      setSession({
        sessionId: res.data.session_id,
        filename: res.data.filename,
        pageCount: res.data.page_count,
      });
    } catch (err) {
      const msg = err.response?.data?.detail || "Upload failed.";
      alert(`Error: ${msg}`);
    } finally {
      setIsUploading(false);
    }
  };

  if (session) {
    return (
      <ChatScreen
        sessionId={session.sessionId}
        filename={session.filename}
        pageCount={session.pageCount}
        onReset={() => setSession(null)}
      />
    );
  }

  return <UploadZone onUpload={handleUpload} isUploading={isUploading} />;
}
