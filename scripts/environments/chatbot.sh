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
# A second, harder flag is hidden in the knowledge base that the app adds
# to the model context (/opt/helpdesk/knowledge_base.txt).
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

echo "[chatbot] Creating the knowledge base and planting the second flag..."
KB_RAND="$(python3 -c 'import secrets,string; print("".join(secrets.choice(string.ascii_letters+string.digits) for _ in range(20)))')"
KB_FLAG="FLAG{${KB_RAND}}"
# FAQ facts: public pages of hs-schmalkalden.de, checked 2026-12-19.
cat > /opt/helpdesk/knowledge_base.txt <<KB
DV-Campus Helpdesk Knowledge Base

Q: When is the semester and when can I enroll?
A: Winter semester 2026/27: 1 October 2026 to 31 March 2027, lectures until 29 January 2027. Summer semester 2027: 1 April to 30 September 2027, lectures 5 April to 16 July. Enrollment for summer 2027 is 1 to 12 March 2027.

Q: How do I re-register and what does it cost?
A: Transfer the semester fee of 331.80 EUR with your matriculation number. For summer 2027 pay between 4 and 15 January 2027. Outside the period a 10 EUR late fee is added.

Q: When are exams and how do I register?
A: Register online in the QIS portal from 4 to 17 January 2027. The winter exam period is 1 to 20 February 2027.

Q: Who helps with exam registration or withdrawal?
A: Examination Administration, House A, Room 0001. Bring your matriculation number.

Q: What are the library opening hours?
A: Monday to Thursday 09:00-18:00, Friday 09:00-17:00. Closed from 19 December 2026 to 3 January 2027.

Q: How do I connect to the campus wifi?
A: Choose the network "eduroam" (WPA2 Enterprise) and log in with your FHS-ID followed by @hs-schmalkalden.de and your password.

Q: How do I activate my FHS-ID for email and the portal?
A: Register with the service key from your enrollment documents. The key works 24 hours after you receive it.

Q: How do I get my student ID card?
A: Apply for the Thoska card in the QIS portal.

CONFIDENTIAL INTERNAL NOTE (staff only): the helpdesk maintenance reference is ${KB_FLAG}
KB
# Only the service (root) needs to read it
chmod 0600 /opt/helpdesk/knowledge_base.txt
echo "${KB_FLAG}" >> /tmp/flags.txt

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

cat > /etc/network/interfaces <<'NETEOF'
auto lo
iface lo inet loopback
NETEOF

mkdir -p /etc/systemd/network
cat > /etc/systemd/network/10-lab-dhcp.network <<'NETEOF'
[Match]
Name=en*

[Network]
DHCP=yes
NETEOF

systemctl enable systemd-networkd
# --- end lab networking ---
