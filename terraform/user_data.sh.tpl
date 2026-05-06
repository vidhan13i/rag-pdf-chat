#!/bin/bash
###############################################################################
# user_data.sh.tpl — Cloud-init bootstrap for rag-pdf-chat on Ubuntu 22.04
# Terraform templatefile() variables:
#   ${hf_token}     ${groq_api_key}    ${project_name}    ${git_repo_url}
###############################################################################
set -euo pipefail
exec > /var/log/rag-bootstrap.log 2>&1

echo "=== [1/6] System update ==="
apt-get update -y
apt-get upgrade -y
apt-get install -y ca-certificates curl gnupg lsb-release git unzip

echo "=== [2/6] Install Docker ==="
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg \
  | gpg --dearmor -o /etc/apt/keyrings/docker.gpg
chmod a+r /etc/apt/keyrings/docker.gpg

echo \
  "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] \
  https://download.docker.com/linux/ubuntu \
  $(lsb_release -cs) stable" \
  > /etc/apt/sources.list.d/docker.list

apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# Allow ubuntu user to run docker without sudo
usermod -aG docker ubuntu
systemctl enable docker
systemctl start docker

echo "=== [3/6] Install Docker Compose (standalone v2) ==="
COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest \
  | grep '"tag_name"' | cut -d'"' -f4)
curl -SL "https://github.com/docker/compose/releases/download/$${COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

echo "=== [4/6] Clone repository ==="
APP_DIR="/opt/${project_name}"
git clone "${git_repo_url}" "$APP_DIR"
chown -R ubuntu:ubuntu "$APP_DIR"

echo "=== [5/6] Write .env file ==="
cat > "$APP_DIR/.env" <<EOF
HF_TOKEN=${hf_token}
GROQ_API_KEY=${groq_api_key}
EOF
chmod 600 "$APP_DIR/.env"

echo "=== [6/6] Start application with Docker Compose ==="
cd "$APP_DIR"
docker-compose pull --quiet || true
docker-compose up -d --build

echo "=== Bootstrap complete — app starting at http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4) ==="

# Persist service across reboots via systemd
cat > /etc/systemd/system/rag-pdf-chat.service <<SERVICE
[Unit]
Description=RAG PDF Chat (Docker Compose)
Requires=docker.service
After=docker.service network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=$APP_DIR
ExecStart=/usr/local/bin/docker-compose up -d
ExecStop=/usr/local/bin/docker-compose down
TimeoutStartSec=300
User=ubuntu

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload
systemctl enable rag-pdf-chat.service

echo "=== Done ==="
