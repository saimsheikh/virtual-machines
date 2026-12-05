#!/bin/bash
set -e

Exam_User="examsadmin"
Exam_pswd="letmein"
Flag_Content="FLAG{lateral_movement_credential_reuse_success}"

useradd -m "$Exam_User"
echo "$Exam_User:$Exam_pswd" | chpasswd

echo "$Flag_Content" > /home/$Exam_User/final_Marks.txt
echo "$Flag_Content" >> /tmp/flags.txt
chown $Exam_User:$Exam_User /home/$Exam_User/final_Marks.txt

echo "Stage 3 setup complete."

