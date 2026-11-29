# ==============================================================================
# Inception — WordPress Dockerfile
# Base: Debian Bookworm (penultimate stable Debian release)
# ==============================================================================
FROM debian:bookworm

ENV DEBIAN_FRONTEND=noninteractive

# Install PHP-FPM, necessary PHP extensions for WordPress, and utilities
RUN apt-get update && \
	apt-get install -y --no-install-recommends \
		php8.2-fpm \
		php8.2-mysql \
		php8.2-curl \
		php8.2-gd \
		php8.2-mbstring \
		php8.2-xml \
		php8.2-zip \
		mariadb-client \
		curl \
		ca-certificates && \
	rm -rf /var/lib/apt/lists/*

# Install WP-CLI (WordPress Command Line Interface)
RUN curl -fsSL -o /usr/local/bin/wp \
		https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar && \
	chmod +x /usr/local/bin/wp

# Copy PHP-FPM pool configuration
COPY conf/www.conf /etc/php/8.2/fpm/pool.d/www.conf

# Copy entrypoint script
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh

# Prepare directory structure with proper permissions
RUN mkdir -p /run/php /var/www/html && \
	chown -R www-data:www-data /var/www/html /run/php

WORKDIR /var/www/html

# Expose internal TCP port 9000 for NGINX proxying
EXPOSE 9000

# Execute init script which bootstraps WordPress and runs php-fpm as PID 1
ENTRYPOINT ["/usr/local/bin/init.sh"]
