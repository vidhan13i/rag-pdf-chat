#!/bin/bash
###############################################################################
# user_data_nodeploy.sh — Cloud-init for rag-pdf-chat (NO git clone)
# Only installs Docker & Docker Compose — app is deployed via Terraform SCP
###############################################################################
set -euo pipefail
exec > /var/log/rag-bootstrap.log 2>&1

echo "=== [1/3] System update ==="
apt-get update -y
apt-get install -y ca-certificates curl gnupg lsb-release

echo "=== [2/3] Install Docker ==="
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

usermod -aG docker ubuntu
systemctl enable docker
systemctl start docker

echo "=== [3/3] Install Docker Compose standalone ==="
COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest \
  | grep '"tag_name"' | cut -d'"' -f4)
curl -SL "https://github.com/docker/compose/releases/download/${COMPOSE_VERSION}/docker-compose-linux-x86_64" \
  -o /usr/local/bin/docker-compose
chmod +x /usr/local/bin/docker-compose
ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

# Systemd service (app files will be uploaded separately by Terraform provisioner)
cat > /etc/systemd/system/rag-pdf-chat.service <<SERVICE
[Unit]
Description=RAG PDF Chat (Docker Compose)
Requires=docker.service
After=docker.service network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
WorkingDirectory=/opt/rag-pdf-chat
ExecStart=/usr/local/bin/docker-compose up -d
ExecStop=/usr/local/bin/docker-compose down
TimeoutStartSec=300
User=ubuntu

[Install]
WantedBy=multi-user.target
SERVICE

systemctl daemon-reload
echo "=== Docker ready — waiting for Terraform to upload app files ==="
