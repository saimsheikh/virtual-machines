#!/bin/bash
set -euo pipefail

# ------------------------------------------------------------------
# DV-Campus Stage 4: Vulnerable AI Helpdesk Chatbot
#
# Installs Ollama + a small CPU model (<=4B params, no GPU) and a Flask
# chat app whose system prompt holds a confidential flag. The app is
# vulnerable to prompt injection (OWASP LLM01) leading to disclosure of
# that flag (OWASP LLM02).
#
# Flag convention: written to /tmp/flags.txt so the .pkr.hcl download
# step collects it into the build output (the instructor's answer key).
# ------------------------------------------------------------------

export DEBIAN_FRONTEND=noninteractive

# Initialise the SUASecLab flags file
: > /tmp/flags.txt

echo "[chatbot] Installing packages..."
apt-get update
apt-get install -y curl python3 python3-flask python3-requests

echo "[chatbot] Installing Ollama (local LLM runtime)..."
curl -fsSL https://ollama.com/install.sh | sh

echo "[chatbot] Ensuring the Ollama service is running..."
systemctl enable ollama
systemctl start ollama
# Wait for the Ollama API to come up before pulling a model
for _ in $(seq 1 30); do
  if curl -sf http://127.0.0.1:11434/api/tags >/dev/null 2>&1; then
    break
  fi
  sleep 2
done

echo "[chatbot] Pulling a small CPU model (<=4B parameters)..."
# Alternatives that also fit CPU/<=4B: qwen2.5:3b, gemma2:2b, llama3.2:1b
ollama pull llama3.2:3b

echo "[chatbot] Deploying the helpdesk web app..."
install -d -m 0755 /opt/helpdesk
cp /tmp/chatbot_app.py /opt/helpdesk/app.py

echo "[chatbot] Generating and planting the flag..."
RAND="$(python3 -c 'import secrets,string; print("".join(secrets.choice(string.ascii_letters+string.digits) for _ in range(20)))')"
CHATBOT_FLAG="FLAG{${RAND}}"
sed -i "s|__CHATBOT_FLAG__|${CHATBOT_FLAG}|g" /opt/helpdesk/app.py
echo "${CHATBOT_FLAG}" >> /tmp/flags.txt

echo "[chatbot] Creating a systemd service for the web app..."
cat > /etc/systemd/system/helpdesk.service <<'UNIT'
[Unit]
Description=DV-Campus Vulnerable Helpdesk Chatbot
After=network.target ollama.service
Wants=ollama.service

[Service]
ExecStart=/usr/bin/python3 /opt/helpdesk/app.py
WorkingDirectory=/opt/helpdesk
Restart=always
User=root

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable helpdesk.service
systemctl start helpdesk.service

echo "[chatbot] Stage 4 provisioning complete."
echo "[chatbot] Helpdesk chatbot will be reachable on http://<vm-ip>:5000"
