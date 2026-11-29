*This project has been created as part of the 42 curriculum by luevange.*

# Inception

[![Docker](https://img.shields.io/badge/Docker-24.0+-2496ED?style=flat&logo=docker&logoColor=white)](https://www.docker.com/)
[![NGINX](https://img.shields.io/badge/NGINX-TLSv1.2%20%7C%20TLSv1.3-009639?style=flat&logo=nginx&logoColor=white)](https://nginx.org)
[![WordPress](https://img.shields.io/badge/WordPress-PHP--FPM%208.2-21759B?style=flat&logo=wordpress&logoColor=white)](https://wordpress.org)
[![MariaDB](https://img.shields.io/badge/MariaDB-10.11-003545?style=flat&logo=mariadb&logoColor=white)](https://mariadb.org)

## Description

Inception is a system administration project. Its goal is to build a small web
infrastructure entirely with **Docker** and **Docker Compose**, inside a virtual machine,
without using any ready-made application image.

The stack serves a **WordPress** website over **HTTPS** and is made of three services,
each in its own container built from `debian:bookworm`:

- **NGINX**: the only entry point, listening on port 443 with TLS 1.2 / 1.3 only;
- **WordPress + PHP-FPM 8.2**: the application, installed and configured with WP-CLI;
- **MariaDB**: the database.

The containers communicate over a private Docker network, restart automatically on
failure, and keep their data in two persistent volumes stored under `/home/luevange/data`
on the host.

```text
                              [ Host / VM ]
                                    │
                    Port 443 (HTTPS)│ TLSv1.2 / TLSv1.3
                                    ▼
                    ┌───────────────────────────────┐
                    │             nginx             │
                    │   TLS termination, static     │
                    │   files, FastCGI proxy        │
                    └───────────────┬───────────────┘
                                    │ FastCGI :9000
            ════════════════════════╪═════ Docker network "inception" ═════
                                    ▼
                    ┌───────────────────────────────┐   TCP :3306   ┌──────────────────┐
                    │           wordpress           ├──────────────►│     mariadb      │
                    │       PHP-FPM 8.2 + WP-CLI    │               │  MariaDB 10.11   │
                    └───────────────┬───────────────┘               └────────┬─────────┘
                                    │                                        │
                       volume "wordpress"                         volume "mariadb"
                                    ▼                                        ▼
                    /home/luevange/data/wordpress            /home/luevange/data/mariadb
```

---

## Instructions

### Prerequisites

- Docker Engine 24+ with the Docker Compose v2 plugin (`docker compose`)
- GNU Make
- `sudo` access to edit `/etc/hosts`

### Installation and execution

```bash
git clone <repository-url> inception && cd inception

# 1. Map the domain to the local machine (once)
sudo sh -c 'echo "127.0.0.1 luevange.42.fr" >> /etc/hosts'

# 2. Build and start everything
make
```

`make` generates `srcs/.env` from `srcs/.env.example` with random passwords (if it does
not exist yet), creates the data folders under `DATA_PATH`, builds the three images and
starts the containers in the background.

Then open **<https://luevange.42.fr>** and accept the self-signed certificate warning.
The administration panel is at **<https://luevange.42.fr/wp-admin>**. The credentials
are in `srcs/.env`.

### Main commands

| Command              | Action                                                                  |
|----------------------|-------------------------------------------------------------------------|
| `make` / `make up`   | Generate `.env` if needed, build images, start containers               |
| `make down`          | Stop and remove containers and network (data kept)                      |
| `make stop` / `start`| Pause / resume containers                                               |
| `make re`            | `down` + `up`                                                           |
| `make status`        | Container state and health                                              |
| `make logs[-<svc>]`  | Follow logs of all services or of `nginx`, `wordpress`, `mariadb`       |
| `make health`        | Check container health and the HTTPS endpoint                           |
| `make fclean`        | Also remove images and Docker volume objects (host data kept)           |
| `make purge`         | Delete all host data after typing `delete` as confirmation              |
| `make help`          | Full list                                                               |

### Further documentation

- [USER_DOC.md](USER_DOC.md): using and administering the running stack.
- [DEV_DOC.md](DEV_DOC.md): environment setup, build process, container and volume
  management, data persistence.

---

## Project description

### How Docker is used

Each service has its own **Dockerfile**, written from scratch from `debian:bookworm`
(the penultimate stable Debian release; the `latest` tag is never used). Every image
installs only what its service needs, copies in a configuration file and an entrypoint
script, and exposes a single port.

**Docker Compose** (`srcs/docker-compose.yml`) describes how the images are built and run:
the private network, the two volumes, the environment file, the restart policy
(`restart: always`) and the start order. The start order is enforced with health checks:
WordPress waits for MariaDB to be healthy, and NGINX waits for WordPress.

Each entrypoint script performs first-run initialization only when its volume is empty,
then replaces itself with the daemon using `exec`. The daemon therefore runs as
**PID 1**, receives Docker's stop signals directly and shuts down cleanly. No
`tail -f`, `sleep infinity` or `while true` loops are used.

The **Makefile** at the root wraps the Compose commands and handles the steps that must
happen on the host: generating `.env` and creating the data folders.

### Sources included in the project

```text
inception/
├── Makefile                     # Build / run / clean automation
├── README.md, USER_DOC.md, DEV_DOC.md
└── srcs/
    ├── .env.example             # Configuration template, without secrets
    ├── docker-compose.yml       # Services, network, volumes
    └── requirements/
        ├── mariadb/
        │   ├── Dockerfile       # mariadb-server + mariadb-client
        │   ├── conf/50-server.cnf   # bind 0.0.0.0:3306, utf8mb4, InnoDB settings
        │   └── tools/init.sh    # creates DB, user, root password on first run; exec mariadbd
        ├── wordpress/
        │   ├── Dockerfile       # php8.2-fpm + extensions + WP-CLI
        │   ├── conf/www.conf    # PHP-FPM pool listening on 0.0.0.0:9000
        │   └── tools/init.sh    # waits for DB, installs WordPress, creates 2 users; exec php-fpm8.2
        └── nginx/
            ├── Dockerfile       # nginx + openssl
            ├── conf/nginx.conf  # 443 only, TLSv1.2/1.3, FastCGI to wordpress:9000
            └── tools/init.sh    # generates self-signed certificate; exec nginx
```

### Main design choices

| Choice | Reason |
|---|---|
| **Debian Bookworm** for all images | Required base (penultimate stable). glibc and standard Debian packages (`php8.2-fpm`, `mariadb-server`) behave predictably, without Alpine's musl differences. |
| **NGINX as the only entry point** | Only `nginx` publishes a port (`443:443`). MariaDB and PHP-FPM use `expose`, so they are reachable only from inside the Docker network. |
| **TLS 1.2 and 1.3 only** | `ssl_protocols TLSv1.2 TLSv1.3;` with modern ECDHE/AES-GCM ciphers. Older protocols are refused. |
| **Self-signed certificate generated at startup** | No private key is stored in the repository or baked into the image. The certificate covers `DOMAIN_NAME`. |
| **PHP-FPM over TCP (`:9000`)** | A Unix socket cannot be shared between two containers without an extra shared volume. TCP on the internal network is the simplest option. |
| **WordPress volume shared with NGINX** | NGINX serves static files (CSS, JS, uploads) directly and sends only `.php` requests to PHP-FPM. |
| **WP-CLI for installation** | WordPress is installed non-interactively and idempotently. The site is ready on first launch, with an administrator (`luevange`, no "admin" in the name) and an `author` user. |
| **Idempotent entrypoints** | Initialization runs only on empty volumes, so restarts and rebuilds never overwrite existing data. |
| **Health checks + `depends_on: service_healthy`** | Services start in the right order without arbitrary `sleep` delays. |

### Virtual Machines vs Docker

| | Virtual machine | Docker container |
|---|---|---|
| Isolation | Full: each VM runs its own kernel on a hypervisor | Process-level: containers share the host kernel and are isolated with namespaces and cgroups |
| Size and startup | Gigabytes, boots in tens of seconds or minutes | Megabytes, starts in about a second |
| Resource overhead | High (a full OS per VM) | Low (just the processes) |
| Reproducibility | Disk images, heavy to version and share | Dockerfiles are small text files, images are layered and cached |
| Security boundary | Stronger | Weaker, since a kernel vulnerability affects all containers |

**In this project** both are used, each where it fits. The VM provides an isolated
machine to work in, as required by the subject. Inside it, Docker runs each service in a
lightweight, reproducible container that can be rebuilt in seconds.

### Secrets vs Environment Variables

| | Environment variables | Docker secrets |
|---|---|---|
| How values are passed | Injected into the process environment (`env_file`, `environment`) | Mounted as files in `/run/secrets/<name>` (tmpfs, in memory) |
| Visibility | Visible to `docker inspect`, `/proc/<pid>/environ`, child processes and sometimes logs | Readable only inside the containers they are granted to, never shown by `docker inspect` |
| Granularity | All variables in `env_file` go to every service that loads it | Each secret is granted only to the services that list it |
| Simplicity | Very simple, supported by every tool | Requires reading files in entrypoints (`$(cat /run/secrets/...)`) |

**In this project** configuration and credentials are passed as **environment
variables** loaded from `srcs/.env`. That file is generated locally with random
passwords, has `600` permissions and is excluded from git. No secret appears in a
Dockerfile, an image layer or the repository. Docker secrets would be the more secure
option because they keep passwords out of `docker inspect` and out of services that do
not need them (NGINX does not need database passwords, for example).

### Docker Network vs Host Network

| | Docker bridge network | Host network (`network_mode: host`) |
|---|---|---|
| Isolation | Each container has its own network stack and IP on a private subnet | Containers share the host's network stack directly |
| Exposure | Nothing is reachable from outside unless explicitly published with `ports:` | Every listening port is directly exposed on the host |
| Name resolution | Built-in DNS: containers reach each other by service name (`mariadb`, `wordpress`) | No service-name DNS; everything uses `localhost` |
| Port conflicts | None between containers | Containers conflict with each other and with host services |

**In this project** a user-defined bridge network named `inception` connects the three
containers. NGINX reaches PHP-FPM at `wordpress:9000` and WordPress reaches the database
at `mariadb:3306`, while only port 443 of NGINX is published to the host. The subject
forbids `network: host` and `--link`, and the bridge network is also what provides the
isolation of the database.

### Docker Volumes vs Bind Mounts

| | Docker named volume | Bind mount |
|---|---|---|
| Managed by | Docker (`docker volume ls / inspect / rm`) | The user: any host path is mounted as is |
| Location | `/var/lib/docker/volumes/...` by default | Any path chosen on the host |
| Declared in Compose | Top-level `volumes:` section, referenced by name | Inline path, e.g. `./data:/var/lib/mysql` |
| Portability | Independent of the host directory layout | Depends on that path existing on the host |
| Typical use | Persistent application data | Development (live source code), config files |

**In this project** the two persistent storages are **named volumes** (`mariadb` and
`wordpress`), as required by the subject. They use the `local` driver with bind options,
so their data is physically stored in `/home/luevange/data` on the host:

```yaml
volumes:
  mariadb:
    driver: local
    driver_opts: { type: none, o: bind, device: ${DATA_PATH}/mariadb }
```

This combines both approaches. Docker still manages the volumes by name (they appear in
`docker volume ls`), while the data lives in a known host folder that survives
`docker compose down -v` and image rebuilds.

---

## Resources

### Documentation

- [Docker documentation](https://docs.docker.com/): [Dockerfile reference](https://docs.docker.com/reference/dockerfile/), [Compose file reference](https://docs.docker.com/reference/compose-file/)
- [Docker: Volumes](https://docs.docker.com/engine/storage/volumes/) and [Bind mounts](https://docs.docker.com/engine/storage/bind-mounts/)
- [Docker: Networking overview](https://docs.docker.com/engine/network/) and [bridge networks](https://docs.docker.com/engine/network/drivers/bridge/)
- [Docker: Manage secrets in Compose](https://docs.docker.com/compose/how-tos/use-secrets/)
- [Docker best practices: one process per container, PID 1](https://docs.docker.com/build/building/best-practices/)
- [NGINX: Configuring HTTPS servers](https://nginx.org/en/docs/http/configuring_https_servers.html)
- [NGINX: ngx_http_fastcgi_module](https://nginx.org/en/docs/http/ngx_http_fastcgi_module.html)
- [PHP-FPM configuration](https://www.php.net/manual/en/install.fpm.configuration.php)
- [WP-CLI commands](https://developer.wordpress.org/cli/commands/)
- [WordPress: wp-config.php](https://developer.wordpress.org/advanced-administration/wordpress/wp-config/)
- [MariaDB: mariadb-install-db](https://mariadb.com/kb/en/mariadb-install-db/) and [server system variables](https://mariadb.com/kb/en/server-system-variables/)

### Articles

- [Mozilla SSL Configuration Generator](https://ssl-config.mozilla.org/) (TLS protocols and cipher suites)
- [Docker and the PID 1 zombie reaping problem](https://blog.phusion.nl/2015/01/20/docker-and-the-pid-1-zombie-reaping-problem/)
- [Containers vs virtual machines (Docker)](https://www.docker.com/resources/what-container/)

### Use of AI

AI (Claude) was used as an assistant for the following tasks:

- **Documentation**: drafting and structuring `README.md`, `USER_DOC.md` and `DEV_DOC.md`
  from the existing Makefile, Compose file and scripts.
- **Explanations**: clarifying concepts (PID 1 and signal handling, FastCGI, named
  volumes with bind options, secrets vs environment variables) while studying the
  subject.
- **Review**: checking configuration files against the subject requirements and spotting
  issues, such as a committed `.env` file.

All Dockerfiles, configuration files and scripts were written, tested and understood by
the author. Any AI suggestion was verified against the official documentation and by
running the stack before being kept.
