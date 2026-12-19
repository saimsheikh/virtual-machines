<?php
declare(strict_types=1);

$installDir = '/var/www/opensis/install';

function createUpdatedByTriggers(mysqli $db, string $dbName): void
{
    $tables = $db->prepare(
        "SELECT DISTINCT TABLE_NAME
         FROM INFORMATION_SCHEMA.COLUMNS
         WHERE COLUMN_NAME = 'updated_by'
         AND TABLE_SCHEMA = ?"
    );

    $tables->bind_param('s', $dbName);
    $tables->execute();
    $result = $tables->get_result();

    while ($row = $result->fetch_assoc()) {
        $tableName = $row['TABLE_NAME'];

        if (!preg_match('/^[a-zA-Z0-9_]+$/', $tableName)) {
            throw new RuntimeException('Unexpected table name.');
        }

        $newValue = ($tableName === 'login_records')
            ? 'NEW.staff_id'
            : '@userId';

        $db->query("DROP TRIGGER IF EXISTS `{$tableName}_updated_by_before_insert`");
        $db->query(
            "CREATE TRIGGER `{$tableName}_updated_by_before_insert`
             BEFORE INSERT ON `{$tableName}`
             FOR EACH ROW SET NEW.updated_by = {$newValue}"
        );

        $db->query("DROP TRIGGER IF EXISTS `{$tableName}_updated_by_before_update`");
        $db->query(
            "CREATE TRIGGER `{$tableName}_updated_by_before_update`
             BEFORE UPDATE ON `{$tableName}`
             FOR EACH ROW SET NEW.updated_by = {$newValue}"
        );
    }

    $tables->close();

    $timestamps = $db->prepare(
        "SELECT DISTINCT TABLE_NAME
         FROM INFORMATION_SCHEMA.COLUMNS
         WHERE COLUMN_NAME = 'last_updated'
         AND TABLE_SCHEMA = ?"
    );

    $timestamps->bind_param('s', $dbName);
    $timestamps->execute();
    $result = $timestamps->get_result();

    while ($row = $result->fetch_assoc()) {
        $tableName = $row['TABLE_NAME'];

        if (!preg_match('/^[a-zA-Z0-9_]+$/', $tableName)) {
            throw new RuntimeException('Unexpected table name.');
        }

        $db->query(
            "ALTER TABLE `{$tableName}`
             CHANGE `last_updated` `last_updated`
             TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP
             ON UPDATE CURRENT_TIMESTAMP"
        );
    }

    $timestamps->close();
}

$required = [
    'OPENSIS_DB_HOST',
    'OPENSIS_DB_USER',
    'OPENSIS_DB_PASS',
    'OPENSIS_DB_NAME',
    'OPENSIS_ADMIN_USER',
    'OPENSIS_ADMIN_PASSWORD',
];

foreach ($required as $name) {
    if (getenv($name) === false || getenv($name) === '') {
        fwrite(STDERR, "Missing environment variable: {$name}\n");
        exit(1);
    }
}

$dbHost = getenv('OPENSIS_DB_HOST');
$dbUser = getenv('OPENSIS_DB_USER');
$dbPass = getenv('OPENSIS_DB_PASS');
$dbName = getenv('OPENSIS_DB_NAME');
$adminUser = getenv('OPENSIS_ADMIN_USER');
$adminPass = getenv('OPENSIS_ADMIN_PASSWORD');

$schoolName = getenv('OPENSIS_SCHOOL_NAME') ?: 'DV-Campus';
$startDate = getenv('OPENSIS_SCHOOL_START') ?: '2025-08-01';
$endDate = getenv('OPENSIS_SCHOOL_END') ?: '2026-06-30';

foreach ([$startDate, $endDate] as $date) {
    $parsed = DateTime::createFromFormat('!Y-m-d', $date);
    if (!$parsed || $parsed->format('Y-m-d') !== $date) {
        fwrite(STDERR, "Invalid school date: {$date}\n");
        exit(1);
    }
}

if ($endDate <= $startDate) {
    fwrite(STDERR, "School end date must be after start date.\n");
    exit(1);
}

$installDir = realpath($installDir);
if ($installDir === false) {
    fwrite(STDERR, "OpenSIS install directory not found.\n");
    exit(1);
}

chdir($installDir);

$_SESSION = [
    'host' => $dbHost,
    'server' => $dbHost,
    'username' => $dbUser,
    'password' => $dbPass,
    'db' => $dbName,
    'port' => '3306',
    'syear' => (int) date('Y', strtotime($startDate)),
    'sname' => $schoolName,
    'user_school_beg_date' => $startDate,
    'user_school_end_date' => $endDate,
];

require_once '../functions/PragRepFnc.php';

$db = new mysqli($dbHost, $dbUser, $dbPass, $dbName, 3306);

if ($db->connect_error) {
    throw new RuntimeException('Database connection failed: ' . $db->connect_error);
}

$db->set_charset('utf8mb4');

echo "[OpenSIS] Creating updated_by triggers and timestamp settings...\n";
createUpdatedByTriggers($db, $dbName);

echo "[OpenSIS] Initializing school and sample data...\n";

require $installDir . '/SqlForClientSchoolAndSampleDataInc.php';

echo "[OpenSIS] Creating administrator credentials...\n";

require_once '../functions/PasswordHashFnc.php';

$hash = GenerateNewHash($adminPass);

$stmt = $db->prepare(
    'UPDATE staff SET first_name = ?, last_name = ?, middle_name = ?, email = ?, profile_id = 0 WHERE staff_id = 1'
);

$firstName = getenv('OPENSIS_ADMIN_FIRST_NAME') ?: 'DV';
$lastName = getenv('OPENSIS_ADMIN_LAST_NAME') ?: 'Administrator';
$middleName = '';
$email = getenv('OPENSIS_ADMIN_EMAIL') ?: 'admin@dv-campus.local';

$stmt->bind_param('ssss', $firstName, $lastName, $middleName, $email);
$stmt->execute();

$stmt = $db->prepare(
    'UPDATE login_authentication SET username = ?, password = ? WHERE user_id = 1 AND profile_id = 0'
);

$stmt->bind_param('ss', $adminUser, $hash);
$stmt->execute();

if ($stmt->affected_rows < 0) {
    throw new RuntimeException('Administrator update failed.');
}

$stmt->close();

$db->close();

echo "[OpenSIS] School, sample data and administrator initialized.\n";
