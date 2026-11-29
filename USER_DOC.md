# User Documentation — Inception

This guide is for anyone who needs to **run, use or administer** the Inception stack
without knowing how it is built internally. For build details, see [DEV_DOC.md](DEV_DOC.md).

---

## 1. What the stack provides

Inception hosts a **WordPress website** served over **HTTPS**. It runs as three
containers that work together:

| Service     | Role                                                                 | Reachable from the host? |
|-------------|----------------------------------------------------------------------|--------------------------|
| `nginx`     | Web server and the single entry point. Handles HTTPS (TLS 1.2 / 1.3). | Yes: port **443** only    |
| `wordpress` | Runs WordPress with PHP-FPM, which generates the pages.              | No (internal only)       |
| `mariadb`   | Database that stores posts, pages, users and settings.               | No (internal only)       |

Only NGINX is reachable from outside. WordPress and MariaDB can only talk to each other
over a private Docker network called `inception`.

Two WordPress accounts are created automatically on first launch:

| Account                 | Role          | Purpose                              |
|-------------------------|---------------|--------------------------------------|
| `luevange` (`WP_ADMIN_USER`) | Administrator | Full control of the site            |
| `marvin` (`WP_USER`)         | Author        | Can write and publish their own posts |

---

## 2. Starting and stopping the project

Run all commands from the root of the repository (the folder containing the `Makefile`).

### First start

```bash
make
```

This creates the credentials file if it does not exist yet, creates the data folders,
builds the images and starts all containers in the background. The first start takes a
few minutes because it downloads packages and WordPress.

### Everyday commands

| Command        | What it does                                                              |
|----------------|---------------------------------------------------------------------------|
| `make` / `make up` | Start the whole stack (and build it if needed)                          |
| `make stop`    | Pause the containers. Nothing is deleted.                                 |
| `make start`   | Resume paused containers                                                  |
| `make restart` | Restart all containers                                                    |
| `make down`    | Stop and remove the containers and network. **Website data is kept.**    |
| `make re`      | Full restart: `down` then `up`                                            |
| `make help`    | List every available command                                              |

> **Your data is safe** with `stop`, `down`, `re`, `clean` and `fclean`.
> Only `make purge` deletes the website and database content, and it asks you to type
> `delete` before doing so.

---

## 3. Accessing the website and the administration panel

### One-time setup: point the domain to your machine

The site answers on the domain **`luevange.42.fr`**. Your computer must know that this
name means "this machine". Check with:

```bash
make hosts
```

If the domain is missing, the command prints the line to run. It is:

```bash
sudo sh -c 'echo "127.0.0.1 luevange.42.fr" >> /etc/hosts'
```

### Open the site

| Page                  | Address                                   |
|-----------------------|-------------------------------------------|
| Website               | <https://luevange.42.fr>                  |
| Administration panel  | <https://luevange.42.fr/wp-admin>         |
| Login page            | <https://luevange.42.fr/wp-login.php>     |

The certificate is **self-signed**, so the browser shows a security warning the first
time. This is expected: choose *Advanced* → *Proceed to luevange.42.fr* (the exact
wording depends on the browser).

The site only works over **HTTPS**. `http://luevange.42.fr` (port 80) is intentionally
not served.

Log in to the administration panel with the administrator account described in the next
section.

---

## 4. Locating and managing credentials

### Where they are

All usernames and passwords are stored in a single file:

```
srcs/.env
```

It is created automatically by `make` (or `make env`) with **random 24-character
passwords**, and readable only by your user (permissions `600`).

To read them:

```bash
grep -E 'USER|PASSWORD' srcs/.env
```

| Variable                | Used for                                           |
|-------------------------|----------------------------------------------------|
| `WP_ADMIN_USER` / `WP_ADMIN_PASSWORD` | WordPress administrator login          |
| `WP_USER` / `WP_USER_PASSWORD`        | WordPress author login                 |
| `MARIADB_USER` / `MARIADB_PASSWORD`   | Account WordPress uses to reach the database |
| `MARIADB_ROOT_PASSWORD`               | Database super-user (maintenance only)  |

> Never share this file and never commit it to git. If you lose it, the passwords
> cannot be recovered from it, but they can be reset (see below).

### Changing a WordPress password

The values in `srcs/.env` are only used **the first time** the site is installed.
Editing the file afterwards does **not** change an existing password.

To change one, either:

- log in to <https://luevange.42.fr/wp-admin>, go to **Users → Profile**, and set a new
  password; or
- use the command line:

  ```bash
  docker exec wordpress wp user update luevange --user_pass='NewStrongPassword' --allow-root
  ```

Then update the matching line in `srcs/.env` so the file stays accurate.

### Starting over with fresh credentials

To regenerate everything from scratch (**this deletes all site content**):

```bash
make purge          # type "delete" when asked
rm srcs/.env        # new random passwords will be generated
make
```

---

## 5. Checking that the services are running correctly

### Quick status

```bash
make status
```

All three containers should show `Up` and **`(healthy)`**:

```
NAME        STATUS                   ...
mariadb     Up 2 minutes (healthy)
nginx       Up 2 minutes (healthy)
wordpress   Up 2 minutes (healthy)
```

Right after starting, `(health: starting)` is normal for up to a minute. The containers
start in order: MariaDB first, then WordPress, then NGINX.

### Automatic health check

```bash
make health
```

It shows the container states and checks that the site answers over HTTPS. A green
`✓ HTTPS responding` means the website works end to end.

### Logs

```bash
make logs              # all services, live (Ctrl+C to quit)
make logs-nginx
make logs-wordpress
make logs-mariadb
```

On a healthy start you should see messages such as:

- `[mariadb] Starting MariaDB server on port 3306...`
- `[wordpress] MariaDB connection established.`
- `[wordpress] Starting PHP-FPM 8.2 on port 9000...`
- `[nginx] Starting NGINX on port 443 (TLSv1.2 & TLSv1.3)...`

### Common problems

| Symptom                                   | Likely cause and fix                                                     |
|-------------------------------------------|--------------------------------------------------------------------------|
| Browser says "site can't be reached"      | Domain not in `/etc/hosts`: run `make hosts`. Or the stack is down: `make status`. |
| Browser security warning                  | Expected (self-signed certificate). Accept and continue.                 |
| A container keeps restarting              | Check its logs (`make logs-<service>`). Often a missing value in `srcs/.env`. |
| `make` fails with `DATA_PATH is not set`  | `srcs/.env` is incomplete. Check the `DATA_PATH=` line.                  |
| Port 443 already in use                   | Another web server is running on the host. Stop it, then `make`.         |
