# ==============================================================================
# Inception — NGINX Dockerfile
# Base: Debian Bookworm (strictly compliant)
# ==============================================================================
FROM debian:bookworm

ENV DEBIAN_FRONTEND=noninteractive

# Install NGINX and OpenSSL for TLS certificate generation
RUN apt-get update && \
	apt-get install -y --no-install-recommends \
		nginx \
		openssl && \
	rm -rf /var/lib/apt/lists/*

# Copy NGINX server configuration template
COPY conf/nginx.conf /etc/nginx/conf.d/default.conf.template

# Remove Debian default site configuration to prevent port 80 conflicts
RUN rm -f /etc/nginx/sites-enabled/default

# Copy entrypoint script
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh

# Strict subject requirement: Only port 443 is exposed
EXPOSE 443

# Start via init script which validates TLS and runs nginx as PID 1
ENTRYPOINT ["/usr/local/bin/init.sh"]
