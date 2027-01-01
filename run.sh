#!/bin/bash
set -euo pipefail

WA_REPO="https://github.com/SUASecLab/workadventure"
WITH_WORKADVENTURE="${WITH_WORKADVENTURE:-no}"

# ---- stop mode ----------------------------------------------------
if [[ "${1:-}" == "--stop" ]]; then
  ./start-websockify.sh --stop 2>/dev/null || true
  ./build-dv-campus.sh --destroy 2>/dev/null || true
  [[ -d ../workadventure ]] && ( cd ../workadventure && docker compose down 2>/dev/null || true )
  echo "[run] DV-Campus stopped."
  exit 0
fi

# ---- 0. preflight: must be root + have nested virt ----------------
[[ $EUID -eq 0 ]] || { echo "Please run with sudo:  sudo ./run.sh"; exit 1; }
if [[ "$(grep -c -E 'vmx|svm' /proc/cpuinfo)" -eq 0 ]]; then
  echo "ERROR: no hardware virtualization available (nested virt is off)."
  echo "       This host cannot run the VMs. Use a nested-virt-capable machine."
  exit 1
fi

# ---- 1. install dependencies --------------------------------------
echo "[run] Installing dependencies..."
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a   # don't prompt on service restarts (unattended runs)
apt-get update
# qemu-system-x86 is the correct package on modern Debian (not qemu-kvm).
# novnc + websockify provide the browser VM consoles (public packages, no private repo).
apt-get install -y qemu-system-x86 qemu-utils libvirt-daemon-system libvirt-clients \
  virtinst git curl unzip docker.io novnc websockify
# packer: install the official binary directly (not in Debian's repos)
if ! command -v packer >/dev/null 2>&1; then
  PACKER_VER=1.11.2
  curl -fsSL "https://releases.hashicorp.com/packer/${PACKER_VER}/packer_${PACKER_VER}_linux_amd64.zip" -o /tmp/packer.zip
  unzip -o /tmp/packer.zip -d /usr/local/bin/
  chmod +x /usr/local/bin/packer
fi
systemctl enable --now libvirtd

# ---- 2. fit smaller hosts (auto-trim the chatbot under ~20 GB) -----
TOTAL_MB=$(free -m | awk '/^Mem:/{print $2}')
echo "[run] Host RAM: ${TOTAL_MB} MB"
if [[ "$TOTAL_MB" -lt 20000 ]]; then
  echo "[run] Trimming chatbot (smaller model + memory) so everything fits."
  sed -i 's/llama3.2:3b/gemma2:2b/g' scripts/environments/chatbot.sh files/chatbot_app.py 2>/dev/null || true
  sed -i 's/|5904|8192|4/|5904|4096|2/' build-dv-campus.sh 2>/dev/null || true
fi

# ---- 3. TLS certs the repo expects --------------------------------
[[ -d files/ca ]] && ( cd files/ca && ./ca.sh ) || true

# ---- 4. build + launch all VMs (the playground) -------------------
echo "[run] Building and launching the VMs (first run is slow)..."
./build-dv-campus.sh

# ---- 5. VM browser consoles (noVNC + websockify) ------------------
echo "[run] Starting the browser VM consoles (noVNC + websockify)..."
./start-websockify.sh

# ---- 6. optional: WorkAdventure world -----------------------------
if [[ "$WITH_WORKADVENTURE" == "yes" ]]; then
  echo "[run] Starting WorkAdventure..."
  [[ -d ../workadventure ]] || git clone -b localEnvironment "$WA_REPO" ../workadventure
  ( cd ../workadventure && cp -n .env.template .env && docker compose up -d )
fi

# ---- 7. summary ---------------------------------------------------
IP=$(hostname -I | awk '{print $1}')
cat <<SUMMARY

==================================================================
 DV-Campus is UP.
 Open these in your browser (the VM consoles):
   OpenSIS (web)   : http://${IP}:6081/vnc.html?host=${IP}&port=6081&autoconnect=true&password=dvcampus
   Privilege esc.  : http://${IP}:6082/vnc.html?host=${IP}&port=6082&autoconnect=true&password=dvcampus
   Exam server     : http://${IP}:6083/vnc.html?host=${IP}&port=6083&autoconnect=true&password=dvcampus
   AI chatbot      : http://${IP}:6084/vnc.html?host=${IP}&port=6084&autoconnect=true&password=dvcampus
   Kali (attacker) : http://${IP}:6085/vnc.html?host=${IP}&port=6085&autoconnect=true&password=dvcampus

 Answer key (all flags): build-dv-campus/flags.txt
 Stop everything       : sudo ./run.sh --stop
==================================================================

 SECURITY: these are deliberately vulnerable VMs. Restrict the
 console ports (6081-6085) and port 80 to YOUR IP only in the
 host firewall / provider panel. Do not expose them to the internet.
SUMMARY
