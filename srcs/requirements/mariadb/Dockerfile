# ==============================================================================
# Inception — MariaDB Dockerfile
# Base: Debian Bookworm (penultimate stable Debian release, strictly compliant)
# ==============================================================================
FROM debian:bookworm

# Avoid interactive dialogs during package installation
ENV DEBIAN_FRONTEND=noninteractive

# Install MariaDB server and client, then purge apt cache in the same layer
RUN apt-get update && \
	apt-get install -y --no-install-recommends \
		mariadb-server \
		mariadb-client && \
	rm -rf /var/lib/apt/lists/*

# Copy custom MariaDB configuration file
COPY conf/50-server.cnf /etc/mysql/mariadb.conf.d/50-server.cnf

# Copy and set execution permissions for the entrypoint initialization script
COPY tools/init.sh /usr/local/bin/init.sh
RUN chmod +x /usr/local/bin/init.sh

# Pre-create necessary runtime directories and fix ownership
RUN mkdir -p /run/mysqld /var/lib/mysql /var/log/mysql && \
	chown -R mysql:mysql /run/mysqld /var/lib/mysql /var/log/mysql

# Only internal port 3306 is exposed to the Docker bridge network
EXPOSE 3306

# The initialization script sets up the DB (if first run) and executes mariadbd as PID 1
ENTRYPOINT ["/usr/local/bin/init.sh"]
