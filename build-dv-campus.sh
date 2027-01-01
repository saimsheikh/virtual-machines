#!/bin/bash
#
# build-dv-campus.sh
# ------------------------------------------------------------------
# SINGLE build file for the DV-Campus scenario.
#
# It does everything in one run:
#   1. builds every DV-Campus VM with Packer,
#   2. collects every flag into one answer key,
#   3. puts the VMs on ONE shared network and launches each with a VNC
#      console (the "playground", same mechanism as the SUASecLab lab).
#
# Run on the lab's Debian 13 KVM host. Requires: packer, qemu-img,
# qemu-system-x86_64, libvirt (virsh).  Run from the repo root.
#
# Usage:
#   ./build-dv-campus.sh [VNC_PASSWORD]
#
# Tear down afterwards with:
#   ./build-dv-campus.sh --destroy
# ------------------------------------------------------------------
set -euo pipefail

VNC_PASS="${1:-dvcampus}"
ROOT_DIR="$(pwd)"
OUT_DIR="${ROOT_DIR}/build-dv-campus"
NET_NAME="dvcampus"
NET_ADDR="192.168.90"          # VMs get 192.168.90.0/24, reachable from each other

# ------------------------------------------------------------------
# CONFIG - one row per VM. VERIFY each row matches the output_directory
# and vm_name set inside that stage's .pkr.hcl.
# Columns: label | pkr_file | build_output_dir | qcow2_name | vnc_port | mem_MiB | vcpu
# ------------------------------------------------------------------
VMS=(
  "kali|kali.pkr.hcl|build-kali|kali_base.qcow2|5905|4096|2"
  "opensis|opensis.pkr.hcl|build-opensis-validation-3|opensis.qcow2|5901|2048|1"
  "privesc|stage2.pkr.hcl|build-stage2-privesc|stage2_privesc.qcow2|5902|2048|1"
  "examserver|suasploitable-examserver.pkr.hcl|build-suasploitable-examserver|suasploitable_examserver.qcow2|5903|2048|1"
  "chatbot|suasploitable-chatbot.pkr.hcl|build-suasploitable-chatbot|suasploitable_chatbot.qcow2|5904|8192|4"
)

# ------------------------------------------------------------------
destroy() {
  echo "[*] Tearing down DV-Campus..."
  for row in "${VMS[@]}"; do
    IFS='|' read -r label _ _ _ _ _ _ <<< "$row"
    sudo virsh destroy "dvcampus-${label}" 2>/dev/null || true
  done
  sudo virsh net-destroy "$NET_NAME" 2>/dev/null || true
  echo "[*] Done."
}

if [[ "${1:-}" == "--destroy" ]]; then destroy; exit 0; fi

# ---- preflight -----------------------------------------------------
for bin in packer qemu-img qemu-system-x86_64 virsh; do
  command -v "$bin" >/dev/null 2>&1 || { echo "ERROR: '$bin' not found. Install it first."; exit 1; }
done
mkdir -p "$OUT_DIR"

# Install the QEMU Packer plugin once (the templates have no required_plugins block)
echo "[*] Installing the QEMU Packer plugin..."
packer init qemu-plugin.pkr.hcl

# CA certs the repo expects before building.
# (download-dependencies.sh is intentionally NOT called: it fetches the Contiki/IoT
#  toolchains — Java, Ant, ARM/MSP GCC, ActiveMQ — which the DV-Campus VMs never use.)
if [[ -d files/ca && ! -f files/ca/suaseclab_ca.crt ]]; then ( cd files/ca && ./ca.sh ) || true; fi

# ---- 1. build every VM --------------------------------------------
for row in "${VMS[@]}"; do
  IFS='|' read -r label pkr outdir qcow2 _ _ _ <<< "$row"
  if [[ -f "${outdir}/${qcow2}" ]]; then
    echo "[build] ${label}: already built (${outdir}/${qcow2}), skipping."
  else
    echo "[build] ${label}: packer build ${pkr} ..."
    packer build "${pkr}"
  fi
done
echo "[+] All VMs built."

# ---- 2. collect flags into one answer key -------------------------
: > "${OUT_DIR}/flags.txt"
for row in "${VMS[@]}"; do
  IFS='|' read -r label _ outdir _ _ _ _ <<< "$row"
  if [[ -f "${outdir}/flags.txt" ]]; then
    echo "### ${label} ###" >> "${OUT_DIR}/flags.txt"
    cat "${outdir}/flags.txt" >> "${OUT_DIR}/flags.txt"
    echo "" >> "${OUT_DIR}/flags.txt"
  fi
done
echo "[+] Flags collected -> ${OUT_DIR}/flags.txt"

# ---- 3. shared network --------------------------------------------
if ! sudo virsh net-info "$NET_NAME" >/dev/null 2>&1; then
  cat > "${OUT_DIR}/network.xml" <<EOF
<network>
  <name>${NET_NAME}</name>
  <bridge name="virbr-dvc" stp="on" delay="0"/>
  <ip address="${NET_ADDR}.1" netmask="255.255.255.0">
    <dhcp><range start="${NET_ADDR}.128" end="${NET_ADDR}.254"/></dhcp>
  </ip>
</network>
EOF
  sudo virsh net-create "${OUT_DIR}/network.xml"
  echo "[+] Network ${NET_NAME} (${NET_ADDR}.0/24) created."
fi

# libvirt runs qemu as an unprivileged user by default, which cannot read the
# overlay disks when the repo is checked out under /root (mode 700). Run qemu as
# root so the VM consoles come up regardless of where the repo lives.
if ! sudo grep -q '^user = "root"' /etc/libvirt/qemu.conf 2>/dev/null; then
  echo 'user = "root"'  | sudo tee -a /etc/libvirt/qemu.conf >/dev/null
  echo 'group = "root"' | sudo tee -a /etc/libvirt/qemu.conf >/dev/null
  sudo systemctl restart libvirtd
  echo "[+] libvirt configured to run qemu as root."
fi

# ---- 4. launch each VM with a VNC console -------------------------
for row in "${VMS[@]}"; do
  IFS='|' read -r label pkr outdir qcow2 vnc mem vcpu <<< "$row"
  dom="dvcampus-${label}"
  disk="${outdir}/${label}.overlay.qcow2"

  # fresh overlay each run so the base image stays clean
  rm -f "$disk"
  qemu-img create -f qcow2 -F qcow2 -b "$(realpath "${outdir}/${qcow2}")" "$disk" >/dev/null

  # Kali mounts a 9p share tagged "share" (see scripts/fs_share.sh); provide it
  # only for the Kali box. Other VMs don't use it.
  share_xml=""
  if [[ "$label" == "kali" ]]; then
    share_dir="${OUT_DIR}/share"
    mkdir -p "$share_dir"
    share_xml="    <filesystem type=\"mount\" accessmode=\"mapped\">
      <source dir=\"$(realpath "$share_dir")\"/>
      <target dir=\"share\"/>
    </filesystem>"
  fi

  cat > "${OUT_DIR}/${label}.xml" <<EOF
<domain type="kvm">
  <name>${dom}</name>
  <memory unit="MiB">${mem}</memory>
  <vcpu>${vcpu}</vcpu>
  <os><type arch="x86_64" machine="q35">hvm</type><boot dev="hd"/></os>
  <features><acpi/><apic/></features>
  <cpu mode="host-passthrough"/>
  <clock offset="utc"/>
  <on_poweroff>destroy</on_poweroff>
  <devices>
    <emulator>/usr/bin/qemu-system-x86_64</emulator>
    <disk type="file" device="disk">
      <driver name="qemu" type="qcow2"/>
      <source file="$(realpath "$disk")"/>
      <target dev="vda" bus="virtio"/>
    </disk>
    <interface type="network">
      <source network="${NET_NAME}"/>
      <model type="virtio"/>
    </interface>
    <graphics type="vnc" port="${vnc}" autoport="no" listen="0.0.0.0" passwd="${VNC_PASS}"/>
    <video><model type="qxl"/></video>
${share_xml}
    <serial type="pty"><target port="0"/></serial>
    <console type="pty"><target type="serial" port="0"/></console>
  </devices>
</domain>
EOF
  sudo virsh create "${OUT_DIR}/${label}.xml"
  echo "[launch] ${label} up  ->  VNC ${vnc}"
done

echo ""
echo "=============================================================="
echo " DV-Campus playground is running."
echo " Network : ${NET_ADDR}.0/24 (${NET_NAME})"
echo " Attack from the Kali box (VNC 5905) at the other VMs."
echo " VNC password: ${VNC_PASS}"
echo " Answer key  : ${OUT_DIR}/flags.txt"
echo " Tear down   : ./build-dv-campus.sh --destroy"
echo "=============================================================="
