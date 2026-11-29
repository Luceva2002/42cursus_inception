#!/bin/sh
# ==============================================================================
# Inception — MariaDB Entrypoint Script
# Initializes the database on first run and hands over PID 1 to mariadbd.
# ==============================================================================
set -eu

DATADIR="/var/lib/mysql"
RUNDIR="/run/mysqld"

# Ensure socket and runtime directories exist with correct permissions
mkdir -p "$DATADIR" "$RUNDIR"
chown -R mysql:mysql "$DATADIR" "$RUNDIR"
chmod 755 "$RUNDIR"

# Validate mandatory environment variables
if [ -z "${MARIADB_DATABASE:-}" ] || \
   [ -z "${MARIADB_USER:-}" ] || \
   [ -z "${MARIADB_PASSWORD:-}" ] || \
   [ -z "${MARIADB_ROOT_PASSWORD:-}" ]; then
	echo "[mariadb-error] Missing mandatory environment variables:" >&2
	echo "                MARIADB_DATABASE, MARIADB_USER, MARIADB_PASSWORD, MARIADB_ROOT_PASSWORD" >&2
	exit 1
fi

# Initialize data directory if it does not already contain a database
if [ ! -d "$DATADIR/mysql" ]; then
	echo "[mariadb] First launch detected: initializing system database..."
	mariadb-install-db --user=mysql --datadir="$DATADIR" --skip-test-db >/dev/null

	# Generate temporary initialization SQL script
	INIT_SQL="/tmp/mariadb-init.sql"
	cat > "$INIT_SQL" <<-SQL
		USE mysql;
		FLUSH PRIVILEGES;

		-- Secure root account for local socket administration
		ALTER USER 'root'@'localhost' IDENTIFIED BY '${MARIADB_ROOT_PASSWORD}';

		-- Create application database
		CREATE DATABASE IF NOT EXISTS \`${MARIADB_DATABASE}\` CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

		-- Create application user and grant permissions on application database
		CREATE USER IF NOT EXISTS '${MARIADB_USER}'@'%' IDENTIFIED BY '${MARIADB_PASSWORD}';
		GRANT ALL PRIVILEGES ON \`${MARIADB_DATABASE}\`.* TO '${MARIADB_USER}'@'%';

		-- Security cleanup: remove anonymous users and test database
		DELETE FROM mysql.user WHERE User='';
		DROP DATABASE IF EXISTS test;
		DELETE FROM mysql.db WHERE Db='test' OR Db='test\\_%';

		FLUSH PRIVILEGES;
	SQL

	# Bootstrap the database with initialization script without starting external network
	echo "[mariadb] Applying initial database schema and credentials..."
	mariadbd --user=mysql --bootstrap < "$INIT_SQL"
	rm -f "$INIT_SQL"

	echo "[mariadb] Database '${MARIADB_DATABASE}' and user '${MARIADB_USER}' successfully initialized."
else
	echo "[mariadb] Existing database detected in $DATADIR, skipping initialization."
fi

# Execute the MariaDB daemon replacing this shell process (takes PID 1)
# Ensures clean shutdown handling when container receives SIGTERM/SIGINT.
echo "[mariadb] Starting MariaDB server on port 3306..."
exec mariadbd --user=mysql --console
