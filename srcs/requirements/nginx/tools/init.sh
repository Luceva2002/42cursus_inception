#!/bin/sh
# ==============================================================================
# Inception — NGINX Entrypoint Script
# Dynamically configures TLS certificates and domain name, then runs NGINX.
# ==============================================================================
set -eu

SSL_DIR="/etc/nginx/ssl"
CONF_TEMPLATE="/etc/nginx/conf.d/default.conf.template"
CONF_TARGET="/etc/nginx/conf.d/default.conf"
DOMAIN="${DOMAIN_NAME:-luevange.42.fr}"

mkdir -p "$SSL_DIR"

# Generate self-signed TLS certificate if not already present
if [ ! -f "$SSL_DIR/inception.crt" ] || [ ! -f "$SSL_DIR/inception.key" ]; then
	echo "[nginx] Generating self-signed TLS certificate for domain: ${DOMAIN}..."
	openssl req -x509 -nodes -days 365 \
		-newkey rsa:2048 \
		-keyout "$SSL_DIR/inception.key" \
		-out "$SSL_DIR/inception.crt" \
		-subj "/C=IT/ST=Lazio/L=Rome/O=42/OU=42Roma/CN=${DOMAIN}" \
		-addext "subjectAltName=DNS:${DOMAIN},DNS:localhost,IP:127.0.0.1" 2>/dev/null || \
	openssl req -x509 -nodes -days 365 \
		-newkey rsa:2048 \
		-keyout "$SSL_DIR/inception.key" \
		-out "$SSL_DIR/inception.crt" \
		-subj "/C=IT/ST=Lazio/L=Rome/O=42/OU=42Roma/CN=${DOMAIN}"
	chmod 600 "$SSL_DIR/inception.key"
	chmod 644 "$SSL_DIR/inception.crt"
fi

# Render configuration from template dynamically (idempotent across restarts)
sed "s/DOMAIN_NAME_PLACEHOLDER/${DOMAIN}/g" "$CONF_TEMPLATE" > "$CONF_TARGET"

# Validate configuration syntax
echo "[nginx] Testing NGINX configuration..."
nginx -t

echo "[nginx] Starting NGINX on port 443 (TLSv1.2 & TLSv1.3)..."
exec nginx -g "daemon off;"
