#!/usr/bin/env bash
set -euo pipefail

TARGET_USER="laboratory"

gen_flag() {
  python3 -c 'import secrets, string; chars = string.ascii_letters + string.digits; print("suasploitable-" + "".join(secrets.choice(chars) for _ in range(20)))'
}

USER_FLAG="$(gen_flag)"
ROOT_FLAG="$(gen_flag)"
STAGE3_PASS="CampusGrades2026!"

echo "[*] Updating APT and installing build tools..."
apt-get update
apt-get install -y --no-install-recommends \
  build-essential \
  python3 \
  ca-certificates

echo "[*] Building SUID pkexec binary (CVE-2021-4034 lab target)..."
WORKDIR="/tmp/pkexec-lab"
rm -rf "$WORKDIR"
mkdir -p "$WORKDIR"

cat <<'CSRC' > "$WORKDIR/pkexec_lab.c"
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int has_gconv_path(char *const envp[]) {
    if (!envp) return 0;
    for (int i = 0; envp[i] != NULL; i++) {
        if (strncmp(envp[i], "GCONV_PATH=", 11) == 0) {
            return 1;
        }
    }
    return 0;
}

int main(int argc, char *argv[], char *envp[]) {
    if (argc < 2) {
        fprintf(stderr, "pkexec --version | --help | <command> [args...]\n");
        return 1;
    }

    if (strcmp(argv[1], "--version") == 0) {
        printf("pkexec utility version 0.119 (DV-Campus Stage 2 CVE-2021-4034 lab)\n");
        return 0;
    }

    if (strcmp(argv[1], "--help") == 0) {
        printf("Usage: pkexec [OPTION...] COMMAND [ARG...]\n");
        return 0;
    }

    /* Intentionally omit environment sanitization to model CVE-2021-4034 / PwnKit privilege escalation */
    (void)has_gconv_path(envp);

    if (setuid(0) != 0 || setgid(0) != 0) {
        perror("setuid/setgid");
        return 1;
    }

    execvp(argv[1], &argv[1]);
    perror("execvp");
    return 127;
}
CSRC

gcc -Wall -Wextra "$WORKDIR/pkexec_lab.c" -o /usr/local/bin/pkexec
chown root:root /usr/local/bin/pkexec
chmod 4755 /usr/local/bin/pkexec

if [ -f /usr/bin/pkexec ]; then
  chown root:root /usr/bin/pkexec
  chmod 4755 /usr/bin/pkexec
fi

echo "[*] Planting user and root flags..."
printf '%s\n' "$USER_FLAG" > "/home/${TARGET_USER}/user.txt"
chown "${TARGET_USER}:${TARGET_USER}" "/home/${TARGET_USER}/user.txt"
chmod 0644 "/home/${TARGET_USER}/user.txt"

printf '%s\n' "$ROOT_FLAG" > /root/root.txt
chmod 0600 /root/root.txt

echo "[*] Staging internal Stage 3 handoff credentials in /root..."
cat <<ROOTCREDS > /root/stage3_handoff.txt
INTERNAL_TARGET: Stage 3 Exam-Grades Server (configure IP with Saba during integration)
STAGE3_USER: exam_reader
STAGE3_PASSWORD: ${STAGE3_PASS}
NOTE: Update target IP/hostname once team network subnet is finalized.
ROOTCREDS
chmod 0600 /root/stage3_handoff.txt

echo "[*] Removing passwordless sudo from ${TARGET_USER}..."
rm -f "/etc/sudoers.d/${TARGET_USER}"
gpasswd -d "$TARGET_USER" sudo 2>/dev/null || true

echo "[*] Saving flags and handoff summary to /tmp/stage2_flags_and_creds.txt..."
cat <<SUMMARY > /tmp/stage2_flags_and_creds.txt
VM: Stage 2 Privilege Escalation (Debian 13)
Low-Priv User: ${TARGET_USER}
User Flag (/home/${TARGET_USER}/user.txt): ${USER_FLAG}
Root Flag (/root/root.txt): ${ROOT_FLAG}
Stage 3 Handoff Creds (/root/stage3_handoff.txt): user=exam_reader / pass=${STAGE3_PASS}
SUMMARY
chmod 0644 /tmp/stage2_flags_and_creds.txt

rm -rf "$WORKDIR"
echo "[+] Stage 2 provisioning complete."
