#!/bin/bash
set -e


Exam_User="exam_reader"
Exam_pswd="CampusGrades2026!"
Flag_Content="FLAG{lateral_movement_credential_reuse_success}"

apt-get update && apt-get install -y openssh-server
systemctl enable ssh
systemctl start ssh

useradd -m "$Exam_User"
echo "$Exam_User:$Exam_pswd" | chpasswd

echo "$Flag_Content" > /home/$Exam_User/final_Marks.txt
echo "$Flag_Content" >> /tmp/flags.txt
chown $Exam_User:$Exam_User /home/$Exam_User/final_Marks.txt

echo "Stage 3 setup complete."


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
