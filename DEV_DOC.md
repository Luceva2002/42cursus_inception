# Developer Documentation — Inception

This guide explains how to set up, build, operate and debug the Inception stack as a
developer. For day-to-day usage, see [USER_DOC.md](USER_DOC.md).

---

## 1. Setting up the environment from scratch

### 1.1 Prerequisites

| Tool                     | Minimum version | Check with                  |
|--------------------------|-----------------|-----------------------------|
| Docker Engine            | 24+             | `docker --version`          |
| Docker Compose plugin (v2) | 2.20+         | `docker compose version`    |
| GNU Make                 | any             | `make --version`            |
| `curl`                   | any             | used by `make health`       |
| `sudo` access            | —               | to edit `/etc/hosts`        |

The project is meant to run on the 42 Linux virtual machine. It also runs on macOS with
Docker Desktop (only `DATA_PATH` changes, see below).

Your user must be able to run Docker without `sudo`:

```bash
sudo usermod -aG docker "$USER"   # then log out and back in
```

### 1.2 Repository layout

```text
inception/
├── Makefile                      # Entry point for every operation
├── USER_DOC.md / DEV_DOC.md / README.md
└── srcs/
    ├── .env.example              # Template (committed, no secrets)
    ├── .env                      # Real configuration + secrets (must NOT be committed)
    ├── docker-compose.yml        # Services, network, volumes
    └── requirements/
        ├── mariadb/   { Dockerfile, conf/50-server.cnf, tools/init.sh }
        ├── wordpress/ { Dockerfile, conf/www.conf,      tools/init.sh }
        └── nginx/     { Dockerfile, conf/nginx.conf,    tools/init.sh }
```

Each service follows the same pattern: a `Dockerfile` based on `debian:bookworm`, a
configuration file in `conf/`, and an entrypoint `tools/init.sh` that performs first-run
setup and then `exec`s the daemon so it runs as **PID 1**.

### 1.3 Configuration file and secrets

All configuration lives in **`srcs/.env`**, generated from `srcs/.env.example`:

```bash
make env
```

This target:

1. copies `srcs/.env.example` to `srcs/.env`;
2. fills every empty `*_PASSWORD=` with a random 24-character alphanumeric string
   (from `/dev/urandom`);
3. sets `DATA_PATH` to `/home/$USER/data` on Linux or `$HOME/data` on macOS;
4. applies `chmod 600`.

If `srcs/.env` already exists it is **never overwritten**, so existing credentials are
kept. Delete it to regenerate.

| Variable                | Description                                                    |
|-------------------------|----------------------------------------------------------------|
| `DOMAIN_NAME`           | Domain served by NGINX and written into the TLS certificate    |
| `DATA_PATH`             | Host folder holding persistent data (see section 4)            |
| `MARIADB_DATABASE`      | Name of the WordPress database                                 |
| `MARIADB_USER` / `MARIADB_PASSWORD` | Application DB account (granted on `MARIADB_DATABASE` only) |
| `MARIADB_ROOT_PASSWORD` | MariaDB `root@localhost` password                              |
| `WP_TITLE`, `WP_URL`    | Site title and public URL                                      |
| `WP_ADMIN_USER` / `_PASSWORD` / `_EMAIL` | Administrator account. Must **not** contain `admin` (the WordPress entrypoint refuses to start otherwise) |
| `WP_USER` / `_PASSWORD` / `_EMAIL` | Second account, created with role `author`        |

**How secrets reach the containers:** `docker-compose.yml` loads `srcs/.env` into every
service through `env_file: .env`. The entrypoint scripts read them as environment
variables. No secret is written into a Dockerfile or baked into an image.

**Keeping secrets out of git:** `.gitignore` contains `.env`. Note that `.gitignore` does
not affect files that are already tracked. If `srcs/.env` was ever committed, untrack it
and rotate the passwords:

```bash
git rm --cached srcs/.env .env
git commit -m "Stop tracking .env files"
```

### 1.4 Local DNS

`DOMAIN_NAME` must resolve to the machine running Docker:

```bash
make hosts   # checks /etc/hosts and prints the command to add the entry if missing
```

---

## 2. Building and launching the project

### 2.1 With the Makefile (recommended)

```bash
make          # = make up
```

`make up` runs, in order:

1. `srcs/.env` — generated if missing (see 1.3);
2. `dirs` — `mkdir -p $DATA_PATH/mariadb $DATA_PATH/wordpress`. These must exist because
   the volumes are bind-mounted onto them;
3. `docker compose -f srcs/docker-compose.yml up -d --build`.

To build images without starting them: `make build`.

### 2.2 Startup sequence

Compose enforces the order through health checks (`depends_on: condition: service_healthy`):

```text
mariadb  ── healthy when `mariadb-admin ping` succeeds
   │
   ▼
wordpress ── healthy when /var/www/html/wp-config.php exists
   │
   ▼
nginx    ── healthy when `nginx -t` passes; publishes 443:443
```

What each entrypoint does on the **first** run (empty volumes):

| Service     | First run                                                                                               | Later runs |
|-------------|---------------------------------------------------------------------------------------------------------|------------|
| `mariadb`   | `mariadb-install-db`, then a bootstrap SQL script: set root password, create DB + user, drop test DB and anonymous users | Detects `/var/lib/mysql/mysql` and skips init |
| `wordpress` | Waits for MariaDB (30 × 2 s), `wp core download`, `wp config create`, `wp core install`, `wp user create` | Detects `wp-config.php` / installed core and skips |
| `nginx`     | Generates a self-signed RSA-2048 certificate for `DOMAIN_NAME`, renders `nginx.conf` from its template | Same (the certificate lives in the container, not in a volume) |

Because initialization only happens on empty volumes, **editing credentials in `.env`
after the first launch has no effect** on the existing database or WordPress users.
To apply new values, run `make purge` and `make` again, or change them in place (see 3.4).

### 2.3 With Docker Compose directly

The Makefile is a thin wrapper. The equivalent raw commands are:

```bash
docker compose -f srcs/docker-compose.yml up -d --build
docker compose -f srcs/docker-compose.yml down
docker compose -f srcs/docker-compose.yml build --no-cache wordpress   # rebuild one image
docker compose -f srcs/docker-compose.yml up -d --build nginx          # recreate one service
```

Compose reads `srcs/.env` automatically, both for `env_file` and for `${...}` substitution
in `docker-compose.yml`, because the file sits next to the compose file.

---

## 3. Managing containers and volumes

### 3.1 Makefile reference

| Command                 | Effect                                                                        |
|-------------------------|-------------------------------------------------------------------------------|
| `make` / `make up`      | Generate `.env`, create data folders, build and start                         |
| `make build`            | Build images only                                                             |
| `make stop` / `make start` | Stop / start existing containers (no removal)                              |
| `make restart`          | Restart all containers                                                        |
| `make down` / `make clean` | Remove containers and the `inception` network                              |
| `make re`               | `down` + `up`                                                                 |
| `make status` / `make ps` | `docker compose ps`                                                         |
| `make logs` / `make logs-<svc>` | Follow logs of all services or of `nginx`, `wordpress`, `mariadb`     |
| `make health`           | Container states + HTTPS probe on `127.0.0.1` with the `Host:` header         |
| `make hosts`            | Check the `/etc/hosts` entry                                                  |
| `make fclean`           | `down -v --rmi local`: also removes the Docker volume objects and local images. Host data is **kept** |
| `make purge`            | `fclean`, then deletes `$DATA_PATH/mariadb` and `$DATA_PATH/wordpress` after you type `delete` |

### 3.2 Inspecting containers

```bash
docker ps                                   # running containers
docker exec -it nginx sh                    # shell inside a container
docker exec nginx cat /proc/1/comm         # PID 1 is the daemon (nginx / mariadbd / php-fpm8.2), not a shell
docker inspect --format '{{json .State.Health}}' mariadb | python3 -m json.tool
```

### 3.3 Inspecting the network

```bash
docker network ls
docker network inspect inception            # the 3 containers and their internal IPs
docker port nginx                           # only 443/tcp -> 0.0.0.0:443
```

`mariadb` (3306) and `wordpress` (9000) use `expose:`, not `ports:`. They are reachable
only from inside the `inception` network, by service name (`mariadb:3306`, `wordpress:9000`).

### 3.4 Working with the database and WordPress

```bash
# SQL shell as the application user (credentials taken from the container env)
docker exec -it mariadb sh -c 'mariadb -u"$MARIADB_USER" -p"$MARIADB_PASSWORD" "$MARIADB_DATABASE"'

# Example queries
#   SHOW TABLES;
#   SELECT user_login, user_email FROM wp_users;

# WP-CLI
docker exec wordpress wp user list --allow-root
docker exec wordpress wp option get siteurl --allow-root
docker exec wordpress wp user update marvin --user_pass='NewPassword' --allow-root
```

### 3.5 Inspecting volumes

```bash
docker volume ls                            # srcs_mariadb, srcs_wordpress
docker volume inspect srcs_mariadb          # Options.device shows the host path
```

The volume names are prefixed with the Compose project name (`srcs`, the folder that
contains `docker-compose.yml`).

### 3.6 Testing TLS

```bash
curl -kI https://luevange.42.fr                                   # 200/301/302
openssl s_client -connect luevange.42.fr:443 -tls1_2 </dev/null   # accepted
openssl s_client -connect luevange.42.fr:443 -tls1_1 </dev/null   # rejected
curl -I http://luevange.42.fr                                     # refused (no port 80)
```

---

## 4. Where data is stored and how it persists

### 4.1 Storage layout

Two named volumes are declared in `docker-compose.yml`. They use the `local` driver with
bind options, so their content is written directly to a folder on the host:

| Volume      | Mounted in container         | Stored on host                | Content                                    |
|-------------|------------------------------|-------------------------------|--------------------------------------------|
| `mariadb`   | `mariadb:/var/lib/mysql`     | `$DATA_PATH/mariadb`          | Database files (InnoDB tables, system DB)  |
| `wordpress` | `wordpress:/var/www/html` and `nginx:/var/www/html` | `$DATA_PATH/wordpress` | WordPress core, `wp-config.php`, themes, plugins, uploads |

```yaml
volumes:
  mariadb:
    driver: local
    driver_opts:
      type: none
      o: bind
      device: ${DATA_PATH}/mariadb
```

`DATA_PATH` is `/home/luevange/data` on the 42 VM, or `$HOME/data` on macOS.

NGINX mounts the same `wordpress` volume so it can serve static files (CSS, JS, images)
directly and pass only `.php` requests to PHP-FPM on `wordpress:9000`.

### 4.2 What survives what

| Action                         | Containers | Images | Docker volume objects | Host data in `$DATA_PATH` | TLS certificate |
|--------------------------------|:----------:|:------:|:---------------------:|:-------------------------:|:---------------:|
| `make stop`                    | kept       | kept   | kept                  | kept                      | kept            |
| `make down` / `clean` / `re`   | removed    | kept   | kept                  | kept                      | regenerated     |
| `make fclean`                  | removed    | removed| removed               | **kept**                  | regenerated     |
| `make purge`                   | removed    | removed| removed               | **deleted**               | regenerated     |
| Host reboot (`restart: always`)| restarted  | kept   | kept                  | kept                      | kept            |

The site content and database live only in `$DATA_PATH`, so they survive any rebuild or
container recreation. On the next `make up`, the entrypoints find the existing data and
skip initialization.

The TLS certificate is created inside the `nginx` container at
`/etc/nginx/ssl/`. It is not persisted, so it is regenerated each time the container is
recreated. That is fine for a self-signed certificate.

### 4.3 Backing up and resetting

```bash
# Backup (stop first for a consistent copy)
make stop
sudo tar czf inception-backup.tar.gz -C "$DATA_PATH" mariadb wordpress
make start

# Full reset (irreversible)
make purge && make
```

`sudo` may be needed because files in `$DATA_PATH` are owned by container users
(`mysql`, `www-data`), whose numeric IDs are not your own user's.
