# EC2 t3.micro Deployment Guide

t3.micro = 1 vCPU, 1 GB RAM. Tight but workable because **no model runs locally** —
all inference goes to Groq's API (Llama 3.3 70B) and HuggingFace Inference API (embeddings).

---

## 1. Launch the EC2 Instance

In AWS Console:

| Setting | Value |
|---|---|
| AMI | Ubuntu 22.04 LTS (free tier eligible) |
| Instance type | t3.micro |
| Key pair | Create new → download `.pem` |
| Storage | 20 GB gp3 (default is fine) |
| Security Group | See below |

**Security Group inbound rules:**

| Type | Port | Source |
|---|---|---|
| SSH | 22 | My IP |
| HTTP | 80 | 0.0.0.0/0 |
| HTTPS | 443 | 0.0.0.0/0 (optional) |

---

## 2. SSH Into the Instance

```bash
chmod 400 your-key.pem
ssh -i your-key.pem ubuntu@<EC2_PUBLIC_IP>
```

---

## 3. Set Up Swap (critical for t3.micro — prevents OOM during pip install)

```bash
sudo fallocate -l 1G /swapfile
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
free -h   # verify swap shows up
```

---

## 4. Install Docker + Docker Compose

```bash
sudo apt update && sudo apt install -y ca-certificates curl gnupg

sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | \
  sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg

echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" | \
  sudo tee /etc/apt/sources.list.d/docker.list

sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

# Run docker without sudo
sudo usermod -aG docker ubuntu
newgrp docker

# Verify
docker --version
docker compose version
```

---

## 5. Clone and Configure the App

```bash
# Option A: if you pushed to GitHub
git clone https://github.com/YOUR_USERNAME/rag-pdf-chat.git
cd rag-pdf-chat

# Option B: upload via scp from your Mac
# scp -i your-key.pem rag-pdf-chat.zip ubuntu@<EC2_IP>:~
# unzip rag-pdf-chat.zip && cd rag-pdf-chat
```

Set your API keys:

```bash
cp .env.example .env
nano .env
```

Paste your keys:
```
HF_TOKEN=hf_xxxxxxxxxxxxxxxxxxxx
GROQ_API_KEY=gsk_xxxxxxxxxxxxxxxxxxxx
```

Save: `Ctrl+O` → Enter → `Ctrl+X`

---

## 6. Build and Start

```bash
docker compose up -d --build
```

First build takes ~5-6 min on t3.micro (pip install is the slow part).
Subsequent starts take ~20 seconds.

Check it's running:

```bash
docker compose ps
docker compose logs -f backend   # watch backend logs
```

Open in browser: **http://\<EC2_PUBLIC_IP\>**

---

## 7. Verify Health

```bash
curl http://localhost/health
# → {"status":"ok"}
```

---

## 8. Auto-restart on Reboot

Docker Compose already has `restart: unless-stopped`. To also start Docker on boot:

```bash
sudo systemctl enable docker
```

---

## 9. Resource Check (t3.micro)

After the app is running, verify memory is comfortable:

```bash
free -h
docker stats --no-stream
```

Expected at idle:
- backend: ~180–220 MB RSS
- frontend (nginx): ~10–20 MB
- Total: ~220–240 MB used out of 1 GB ✓

During PDF processing (embedding call): spikes to ~350–400 MB briefly. The 1 GB swap acts as a safety net.

---

## 10. Useful Commands

```bash
# Stop everything
docker compose down

# Restart just backend
docker compose restart backend

# View live logs
docker compose logs -f

# Rebuild after code changes
docker compose up -d --build

# Check disk usage
df -h
docker system df

# Clean up unused Docker layers (free disk space)
docker system prune -f
```

---

## 11. Optional: Point a Domain + HTTPS

If you have a domain, install Caddy as a reverse proxy (much simpler than nginx + certbot):

```bash
sudo apt install -y debian-keyring debian-archive-keyring apt-transport-https
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/gpg.key' | sudo gpg --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf 'https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt' | sudo tee /etc/apt/sources.list.d/caddy-stable.list
sudo apt update && sudo apt install caddy

sudo nano /etc/caddy/Caddyfile
```

Add:
```
yourdomain.com {
    reverse_proxy localhost:80
}
```

```bash
sudo systemctl restart caddy
# Auto HTTPS via Let's Encrypt — done.
```

---

## API Keys (both free)

| Key | Where to get | Free limits |
|---|---|---|
| `HF_TOKEN` | huggingface.co/settings/tokens | Generous free tier for Inference API |
| `GROQ_API_KEY` | console.groq.com/keys | 14,400 tokens/min, 500K tokens/day free |
