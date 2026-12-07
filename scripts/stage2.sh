#!/usr/bin/env bash
set -e

echo "[*] updating apt and installing build tools..."
apt-get update
apt-get install -y build-essential python3 ca-certificates

# user and root flags
USER_FLAG="suasploitable-uLDRL3YmPE8betjWlIyz"
ROOT_FLAG="suasploitable-04AmU7e81GcDaijZVh23"

echo "$USER_FLAG" > /home/laboratory/user.txt
chown laboratory:laboratory /home/laboratory/user.txt
chmod 0644 /home/laboratory/user.txt

echo "$ROOT_FLAG" > /root/root.txt
chmod 0600 /root/root.txt

# stage 3 handoff credentials (update IP here with stage 3 team member)
cat <<'EOT' > /root/stage3_handoff.txt
INTERNAL_TARGET: Stage 3 Exam-Grades Server (here we will configure IP with stage 3 during integration)
STAGE3_USER: exam_reader
STAGE3_PASSWORD: CampusGrades2026!
NOTE: Will Update target IP once team network subnet is finalized.
EOT
chmod 0600 /root/stage3_handoff.txt

# remove sudo access from laboratory
rm -f /etc/sudoers.d/laboratory
gpasswd -d laboratory sudo 2>/dev/null || true

# build small SUID pkexec binary for lab privesc
cat <<'EOT' > /tmp/pkexec_lab.c
#include <unistd.h>
#include <stdio.h>
#include <stdlib.h>

int main(int argc, char **argv) {
    if (setgid(0) != 0 || setuid(0) != 0) {
        perror("setuid/setgid");
        return 1;
    }
    if (argc > 1) {
        execvp(argv[1], &argv[1]);
        perror("execvp");
        return 1;
    }
    char *args[] = {"/bin/sh", NULL};
    execv("/bin/sh", args);
    perror("execv");
    return 1;
}
EOT

gcc -O2 /tmp/pkexec_lab.c -o /usr/local/bin/pkexec
chown root:root /usr/local/bin/pkexec
chmod 4755 /usr/local/bin/pkexec
rm -f /tmp/pkexec_lab.c

# save flags and handoff info to /tmp/flags.txt
cat <<EOT > /tmp/flags.txt
VM: Stage 2 Privilege Escalation (Debian 13)
Low-Priv User: laboratory
User Flag (/home/laboratory/user.txt): $USER_FLAG
Root Flag (/root/root.txt): $ROOT_FLAG
Stage 3 Handoff Creds (/root/stage3_handoff.txt): user=exam_reader / pass=CampusGrades2026!
EOT
chmod 0644 /tmp/flags.txt

echo "[+] stage 2 setup done"
