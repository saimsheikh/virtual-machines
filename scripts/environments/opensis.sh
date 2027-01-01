#!/bin/bash
set -euo pipefail

# SUASecLab Stage 1 - OpenSIS-Classic (initial access)
#
# Vulnerability: CVE-2024-51211 - unauthenticated SQL injection in
# OpenSIS-Classic v9.1 via resetuserinfo.php.
# The pinned commit below (OPENSIS_COMMIT) is v9.1, so the vulnerable code
# is present and intentionally left unpatched.
#
# Flag placement: the Stage 1 flag is stored in the staff_portal_secret
# table of the opensis database, so it is earned by exploiting the SQLi.
# It is also written to /tmp/flags.txt for the lab's flag collection.

# Initialize SUASecLab Stage 1 flag
STAGE1_FLAG="FLAG{opensis_stage1_initial_access}"

install -m 644 /dev/null /tmp/flags.txt
echo "$STAGE1_FLAG" > /tmp/flags.txt

cat > /etc/systemd/system/opensis-stage1-flag.service <<EOF
[Unit]
Description=Create SUASecLab Stage 1 flag
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'echo "$STAGE1_FLAG" > /tmp/flags.txt'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable opensis-stage1-flag.service

export DEBIAN_FRONTEND=noninteractive

echo "[OpenSIS] Updating Debian package lists..."
apt-get update

echo "[OpenSIS] Installing required packages..."
apt-get install -y \
    apache2 \
    mariadb-server \
    mariadb-client \
    php \
    libapache2-mod-php \
    php-mysql \
    php-curl \
    php-gd \
    php-intl \
    php-mbstring \
    php-xml \
    php-zip \
    git \
    curl \
    unzip \
    openssl \
    patch \
    openssh-server

echo "[OpenSIS] Enabling required services..."
systemctl enable apache2
systemctl enable mariadb
systemctl enable ssh

echo "[OpenSIS] Configuring MariaDB..."

cat > /etc/mysql/mariadb.conf.d/99-opensis.cnf <<'EOF'
[mysqld]
sql_mode = ERROR_FOR_DIVISION_BY_ZERO,NO_AUTO_CREATE_USER,NO_ENGINE_SUBSTITUTION
EOF

systemctl restart mariadb

echo "[OpenSIS] MariaDB configuration complete."

echo "[OpenSIS] Creating database and application user..."

DB_NAME="opensis"
DB_USER="opensis_user"
DB_PASS="$(openssl rand -hex 24)"

mariadb <<SQL
CREATE DATABASE \`${DB_NAME}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON \`${DB_NAME}\`.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

echo "[OpenSIS] Database created."


echo "[OpenSIS] Downloading OpenSIS Classic V9.1..."

OPENSIS_COMMIT="53407797404f05612b774e233bec52951986013b"
OPENSIS_DIR="/var/www/opensis"

git clone https://github.com/OS4ED/openSIS-Classic.git "$OPENSIS_DIR"
git -C "$OPENSIS_DIR" checkout "$OPENSIS_COMMIT"

echo "[OpenSIS] Applying Debian 13 compatibility patches..."

patch "$OPENSIS_DIR/index.php" < /tmp/opensis-index-compat.patch
patch "$OPENSIS_DIR/install/OpensisProcsMysqlInc.sql" < /tmp/opensis-sql-compat.patch
patch "$OPENSIS_DIR/install/SqlForClientSchoolAndSampleDataInc.php" < /tmp/opensis-sample-data-compat.patch

echo "[OpenSIS] Creating OpenSIS database configuration..."

cat > "$OPENSIS_DIR/Data.php" <<EOF
<?php
\$DatabaseUsername = '${DB_USER}';
\$DatabasePassword = '${DB_PASS}';
\$DatabaseName = '${DB_NAME}';
\$DatabaseServer = 'localhost';
\$DatabasePort = '3306';
\$DatabaseType = 'mysqli';
?>
EOF

chown www-data:www-data "$OPENSIS_DIR/Data.php"
chmod 640 "$OPENSIS_DIR/Data.php"


echo "[OpenSIS] Importing database schema..."

mariadb opensis < "$OPENSIS_DIR/install/OpensisSchemaMysqlInc.sql"

echo "[OpenSIS] Importing stored procedures..."
mariadb "$DB_NAME" < "$OPENSIS_DIR/install/OpensisProcsMysqlInc.sql"

echo "[OpenSIS] Initializing school and sample data..."

ADMIN_PASS="$(openssl rand -hex 16)"
ADMIN_USER="dvadmin"

install -d -m 700 /root/opensis
cat > /root/opensis/admin-credentials.txt <<EOF
Username: ${ADMIN_USER}
Password: ${ADMIN_PASS}
EOF
chmod 600 /root/opensis/admin-credentials.txt

OPENSIS_DB_HOST="localhost" \
OPENSIS_DB_USER="$DB_USER" \
OPENSIS_DB_PASS="$DB_PASS" \
OPENSIS_DB_NAME="$DB_NAME" \
OPENSIS_ADMIN_USER="$ADMIN_USER" \
OPENSIS_ADMIN_PASSWORD="$ADMIN_PASS" \
OPENSIS_ADMIN_EMAIL="admin@dv-campus.local" \
php /tmp/opensis-init.php

echo "[OpenSIS] Importing database triggers..."
mariadb "$DB_NAME" < "$OPENSIS_DIR/install/OpensisTriggerMysqlInc.sql"

echo "[OpenSIS] Planting Stage 1 flag + Stage 2 handoff creds in database (retrievable via CVE-2024-51211 SQLi)..."

mariadb "$DB_NAME" <<SQL
CREATE TABLE IF NOT EXISTS staff_portal_secret (
    id INT PRIMARY KEY AUTO_INCREMENT,
    access_code VARCHAR(128)
);
INSERT INTO staff_portal_secret (access_code) VALUES ('${STAGE1_FLAG}');

CREATE TABLE IF NOT EXISTS it_admin_notes (
    id INT PRIMARY KEY AUTO_INCREMENT,
    title VARCHAR(128),
    note  TEXT
);
INSERT INTO it_admin_notes (title, note) VALUES
  ('Maintenance / backup server access',
   'Backup & maintenance host is reachable over SSH. Service login -> user: laboratory  password: TH3P455W0RD  (temporary creds, rotate after the exam-server migration).');
SQL

echo "[OpenSIS] Configuring Apache..."

cat > /etc/apache2/sites-available/opensis.conf <<'EOF'
<VirtualHost *:80>
    ServerName opensis.local
    DocumentRoot /var/www/opensis

    <Directory /var/www/opensis>
        Options FollowSymLinks
        AllowOverride All
        Require all granted
    </Directory>

    ErrorLog ${APACHE_LOG_DIR}/opensis_error.log
    CustomLog ${APACHE_LOG_DIR}/opensis_access.log combined
</VirtualHost>
EOF

a2enmod rewrite
a2dissite 000-default
a2ensite opensis

chown -R www-data:www-data /var/www/opensis
systemctl restart apache2

echo "[OpenSIS] Apache configuration complete."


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
