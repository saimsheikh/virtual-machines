#!/usr/bin/env bash
set -e

echo "[*] updating apt and installing build tools..."
apt-get update
apt-get install -y build-essential python3 ca-certificates

# user and root flags, generated randomly at build time
gen_flag() {
  python3 -c 'import secrets, string; chars = string.ascii_letters + string.digits; print("suasploitable-" + "".join(secrets.choice(chars) for _ in range(20)))'
}
USER_FLAG="$(gen_flag)"
ROOT_FLAG="$(gen_flag)"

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

# build the intentionally insecure SUID-root helper (privesc lab)
# it runs any command it is given as root, with no authentication or validation
cat <<'EOT' > /tmp/backup_helper.c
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

gcc -O2 /tmp/backup_helper.c -o /usr/local/bin/backup-helper
chown root:root /usr/local/bin/backup-helper
chmod 4755 /usr/local/bin/backup-helper
rm -f /tmp/backup_helper.c

# save both flags to /tmp/flags.txt (downloaded by packer as the answer key)
: > /tmp/flags.txt
echo "$USER_FLAG" >> /tmp/flags.txt
echo "$ROOT_FLAG" >> /tmp/flags.txt
chmod 0644 /tmp/flags.txt

echo "[+] stage 2 setup done"
