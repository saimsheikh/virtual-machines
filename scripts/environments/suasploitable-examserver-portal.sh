#!/bin/bash
set -e

DB_NAME="stds_result"
DB_USER="portal_admin"
DB_PSWD="dbpass123"

# --------LAMP stack installation------

apt update
apt install -y apache2 php libapache2-mod-php php-mysql mariadb-server unzip

#--------enable services-------

systemctl enable apache2
systemctl enable mariadb
systemctl start apache2
systemctl start mariadb

#-------downloading Application------

cd /tmp
wget -q https://github.com/ChristyBiju/Student-Result-Management-System/archive/refs/heads/main.zip
unzip -o main.zip

#--------implementation-------

rm -f /var/www/html/index.html
cp -r Student-Result-Management-System-main/* /var/www/html/

#---------database---------

mariadb -e "CREATE DATABASE IF NOT EXISTS $DB_NAME;"
mariadb -e "CREATE USER IF NOT EXISTS '$DB_USER'@'localhost' IDENTIFIED BY '$DB_PSWD';"
mariadb -e "GRANT ALL PRIVILEGES ON $DB_NAME.* TO '$DB_USER'@'localhost';"
mariadb -e "FLUSH PRIVILEGES;"

#--------import application's schema--------

mariadb $DB_NAME < /var/www/html/sql/FINAL.sql

#---------database connection configuration for Application-------

sed -i "s/\$username = \"root\";/\$username = \"$DB_USER\";/" /var/www/html/includes/connection.php
sed -i "s/\$password = \"\";/\$password = \"$DB_PSWD\";/" /var/www/html/includes/connection.php
sed -i "s/\$database = \"FINAL\";/\$database = \"$DB_NAME\";/" /var/www/html/includes/connection.php
echo "FLAG{sql_injection_admin_bypass_success}" >> /tmp/flags.txt
echo "Result portal setup complete."
