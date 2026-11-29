#!/bin/sh
# ==============================================================================
# Inception — WordPress + PHP-FPM Entrypoint Script
# Waits for MariaDB, installs WordPress via WP-CLI, and runs PHP-FPM as PID 1.
# ==============================================================================
set -eu

cd /var/www/html

# ── 1. Validate environment variables ─────────────────────────────────────────
if [ -z "${MARIADB_HOST:-}" ] || \
   [ -z "${MARIADB_DATABASE:-}" ] || \
   [ -z "${MARIADB_USER:-}" ] || \
   [ -z "${MARIADB_PASSWORD:-}" ] || \
   [ -z "${WP_URL:-}" ] || \
   [ -z "${WP_TITLE:-}" ] || \
   [ -z "${WP_ADMIN_USER:-}" ] || \
   [ -z "${WP_ADMIN_PASSWORD:-}" ] || \
   [ -z "${WP_ADMIN_EMAIL:-}" ] || \
   [ -z "${WP_USER:-}" ] || \
   [ -z "${WP_USER_PASSWORD:-}" ] || \
   [ -z "${WP_USER_EMAIL:-}" ]; then
	echo "[wordpress-error] Missing mandatory environment variables." >&2
	exit 1
fi

# Subject requirement check: Administrator username cannot contain 'admin' (case-insensitive)
if echo "$WP_ADMIN_USER" | grep -iq "admin"; then
	echo "[wordpress-error] WP_ADMIN_USER ('$WP_ADMIN_USER') is forbidden: must not contain 'admin'." >&2
	exit 1
fi

# ── 2. Wait for MariaDB to become ready ────────────────────────────────────────
echo "[wordpress] Waiting for MariaDB service at '$MARIADB_HOST:3306'..."
MAX_RETRIES=30
RETRY_COUNT=0

until mariadb-admin ping -h "$MARIADB_HOST" -u "$MARIADB_USER" -p"$MARIADB_PASSWORD" --silent >/dev/null 2>&1; do
	RETRY_COUNT=$((RETRY_COUNT + 1))
	if [ "$RETRY_COUNT" -ge "$MAX_RETRIES" ]; then
		echo "[wordpress-error] Timed out waiting for MariaDB to become reachable." >&2
		exit 1
	fi
	echo "[wordpress] MariaDB is not ready yet... retry $RETRY_COUNT/$MAX_RETRIES"
	sleep 2
done
echo "[wordpress] MariaDB connection established."

# ── 3. Install WordPress if not already present ────────────────────────────────
if [ ! -f "wp-load.php" ]; then
	echo "[wordpress] Downloading WordPress core..."
	wp core download --allow-root
fi

if [ ! -f "wp-config.php" ]; then
	echo "[wordpress] Generating wp-config.php..."
	wp config create --allow-root \
		--dbname="$MARIADB_DATABASE" \
		--dbuser="$MARIADB_USER" \
		--dbpass="$MARIADB_PASSWORD" \
		--dbhost="$MARIADB_HOST"

	# Enforce SSL for administrative actions
	wp config set FORCE_SSL_ADMIN true --raw --allow-root 2>/dev/null || true
fi

if ! wp core is-installed --allow-root 2>/dev/null; then
	echo "[wordpress] Installing WordPress site..."
	wp core install --allow-root \
		--url="$WP_URL" \
		--title="$WP_TITLE" \
		--admin_user="$WP_ADMIN_USER" \
		--admin_password="$WP_ADMIN_PASSWORD" \
		--admin_email="$WP_ADMIN_EMAIL" \
		--skip-email

	echo "[wordpress] Creating second non-administrator user (${WP_USER})..."
	wp user create --allow-root \
		"$WP_USER" "$WP_USER_EMAIL" \
		--role=author \
		--user_pass="$WP_USER_PASSWORD"

	echo "[wordpress] Initial installation complete at ${WP_URL}"
else
	echo "[wordpress] WordPress is already installed. Skipping initial setup."
fi

# ── 4. Set directory permissions ──────────────────────────────────────────────
mkdir -p /run/php
chown -R www-data:www-data /var/www/html /run/php
chmod -R 755 /var/www/html

# ── 5. Launch PHP-FPM in foreground as PID 1 ──────────────────────────────────
echo "[wordpress] Starting PHP-FPM 8.2 on port 9000..."
exec php-fpm8.2 -F
