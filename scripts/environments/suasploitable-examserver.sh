#!/bin/bash
set -e

# Credentials must match the Stage 2 handoff (/root/stage3_handoff.txt on Stage 2)
Exam_User="exam_reader"
Exam_pswd="CampusGrades2026!"
Flag_Content="FLAG{lateral_movement_credential_reuse_success}"

# SSH is the lateral-movement entry point from Stage 2
apt-get update && apt-get install -y openssh-server
systemctl enable ssh
systemctl start ssh

useradd -m "$Exam_User"
echo "$Exam_User:$Exam_pswd" | chpasswd

echo "$Flag_Content" > /home/$Exam_User/final_Marks.txt
echo "$Flag_Content" >> /tmp/flags.txt
chown $Exam_User:$Exam_User /home/$Exam_User/final_Marks.txt

echo "Stage 3 setup complete."

