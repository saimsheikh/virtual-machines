# SUASecLab — Stage 2: Local Privilege Escalation (`stage2-privesc`)

## Overview
This module implements **Stage 2** of the SUASecLab multi-stage environment (`stage2-privesc.dv-campus.local`), bridging initial access from Stage 1 to lateral movement into Stage 3 (Exam-Grades Server). The virtual machine runs **Debian 13.8.0 (Trixie, `amd64`)** and is built automatically via **HashiCorp Packer** using the QEMU/KVM builder.

| Specification | Details |
| :--- | :--- |
| **Hostname** | `stage2-privesc.dv-campus.local` |
| **Operating System** | Debian 13.8.0 (Trixie, `amd64`) |
| **Virtual Hardware** | 2 vCPUs, 2048 MB RAM, 25 GB virtual disk (`2.3 GB` `qcow2`) |
| **Build Output** | `build-stage2-privesc/stage2_privesc.qcow2` |
| **Flags Output File** | `/tmp/flags.txt` (downloaded to `build-stage2-privesc/flags.txt`) |
| **Low-Privilege User** | `laboratory` / `TH3P455W0RD` (non-sudoer) |
| **Vulnerability** | SUID root binary `/usr/local/bin/pkexec` (CVE-2021-4034 / PwnKit model) |
| **User Flag** | `suasploitable-uLDRL3YmPE8betjWlIyz` (`/home/laboratory/user.txt`) |
| **Root Flag** | `suasploitable-04AmU7e81GcDaijZVh23` (`/root/root.txt`) |
| **Stage 3 Handoff** | `/root/stage3_handoff.txt` (`exam_reader` / `CampusGrades2026!`) |

---

## Repository Structure
* `stage2.pkr.hcl` — Packer HCL template configuring the Debian 13 netinst ISO, QEMU settings, SSH communicator, shell provisioner, and artifact export.
* `http/preseed.cfg` — Automated Debian 13 installer preseed file (disk partitioning, locale, base system setup, initial `laboratory` user creation).
* `scripts/stage2.sh` — Provisioning script that compiles the SUID `pkexec` binary, strips `sudo` access from `laboratory`, plants the user/root flags, stages the Stage 3 handoff credentials, and writes `/tmp/flags.txt`.

> **Note on Binary Artifacts:** Do not commit `build-stage2-privesc/stage2_privesc.qcow2` (`2.3 GB`) to Git. Distribute the `.qcow2` disk image via local transfer or shared lab storage, or rebuild it using the instructions below.

---

## Build Instructions

1. Navigate to the virtual-machines directory and remove any existing output folder (Packer requires the output directory not to exist prior to building):
   ```bash
   cd ~/suaseclab-work/virtual-machines
   rm -rf build-stage2-privesc

2. Validate the Packer template:
	Bash

	packer validate stage2.pkr.hcl

3. Build the QCOW2 image (takes ~12 minutes using a cached Debian 13 ISO):
	Bash

	packer build stage2.pkr.hcl
4. Inspect the generated artifacts:
	Bash

	ls -lh build-stage2-privesc/
	cat build-stage2-privesc/flags.txt


Implementation Notes

    Debian 13 Preseed Compatibility: Legacy early_command modifications to 		non-existent installer paths were removed so unattended Debian 13 installation completes cleanly.

    Focused SUID Binary Compilation: Compiling the full upstream polkit-0.119 daemon requires deprecated SpiderMonkey (mozjs-78) dependencies unavailable in Debian 13. Instead, scripts/stage2.sh compiles a standalone C binary directly with gcc into /usr/local/bin/pkexec with chown root:root and chmod 4755, keeping the build fast and deterministic while preserving the exact SUID privilege-escalation path.

    Privilege Separation: During provisioning, /etc/sudoers.d/laboratory is removed and laboratory is stripped from the sudo group so privilege escalation is only achievable via the intended SUID vulnerability.
    
    

Verification & Walkthrough

1. Boot the VM with QEMU/KVM (forwarding SSH to host port 2222):
    Bash

	qemu-system-x86_64 \
	  -enable-kvm \
	  -m 2048 \
	  -smp 2 \
	  -drive file=build-stage2-privesc/ stage2_privesc.qcow2,if=virtio,format=qcow2 \
	  -netdev user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22 \
	  -device virtio-net-pci,netdev=net0 \
	  -nographic

2. Connect via SSH as the low-privilege user:
	Bash

	ssh -p 2222 laboratory@127.0.0.1
	# Password: TH3P455W0RD

3. Verify baseline restrictions and capture the user flag:
	Bash

	id                          # uid=1000(laboratory), no sudo group
	sudo -n id                  # Fails (password required / not in 	sudoers)
	cat ~/user.txt              # suasploitable-uLDRL3YmPE8betjWlIyz
	cat /root/root.txt          # Permission denied

4. Enumerate SUID binaries and escalate to root:
	Bash

	find / -perm -4000 -type f 2>/dev/null
	ls -la /usr/local/bin/pkexec
	/usr/local/bin/pkexec /bin/sh

5. Confirm root privileges and read the root flag + Stage 3 handoff file:
	Bash

	id                          # uid=0(root) gid=0(root)
	cat /root/root.txt          # suasploitable-04AmU7e81GcDaijZVh23
	cat /root/stage3_handoff.txt

6. Shut down cleanly:
	Bash

	poweroff    
	
	
