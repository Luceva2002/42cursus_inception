# ==============================================================================
# Inception — System Automation & Lifecycle Orchestration
# Designed for 42 School Evaluation & Production Grade Reliability
# ==============================================================================

COMPOSE_FILE := srcs/docker-compose.yml
ENV_FILE     := srcs/.env
ENV_TEMPLATE := srcs/.env.example
COMPOSE      := docker compose -f $(COMPOSE_FILE)

# Read dynamic values from .env if present
DATA_PATH   := $(shell [ -f $(ENV_FILE) ] && grep -E '^DATA_PATH=' $(ENV_FILE) | cut -d= -f2-)
DOMAIN_NAME := $(shell [ -f $(ENV_FILE) ] && grep -E '^DOMAIN_NAME=' $(ENV_FILE) | cut -d= -f2-)

# ANSI Color Codes & Styles
BOLD    := \033[1m
CYAN    := \033[36m
GREEN   := \033[32m
YELLOW  := \033[33m
RED     := \033[31m
MAGENTA := \033[35m
RESET   := \033[0m

.PHONY: all up build down stop start restart re clean fclean purge \
        env dirs logs logs-nginx logs-wordpress logs-mariadb ps status health hosts help

# ── Primary Targets ───────────────────────────────────────────────────────────

all: up

up: $(ENV_FILE) dirs
	@printf "$(CYAN)$(BOLD)>>> Building and launching Inception infrastructure...$(RESET)\n"
	@$(COMPOSE) up -d --build
	@printf "\n$(GREEN)$(BOLD)✓ Inception is running!$(RESET)\n"
	@printf "  $(BOLD)Website URL:$(RESET) https://$(DOMAIN_NAME)\n"
	@printf "  $(YELLOW)Note: Using self-signed TLS certificate (browser security bypass required).$(RESET)\n\n"

build: $(ENV_FILE)
	@printf "$(CYAN)$(BOLD)>>> Building container images...$(RESET)\n"
	@$(COMPOSE) build

down:
	@printf "$(YELLOW)>>> Stopping and removing containers and networks...$(RESET)\n"
	@$(COMPOSE) down

stop:
	@printf "$(YELLOW)>>> Stopping containers...$(RESET)\n"
	@$(COMPOSE) stop

start:
	@printf "$(GREEN)>>> Starting containers...$(RESET)\n"
	@$(COMPOSE) start

restart:
	@printf "$(CYAN)>>> Restarting containers...$(RESET)\n"
	@$(COMPOSE) restart

re: down up

# ── Inspection & Diagnostics ──────────────────────────────────────────────────

ps status:
	@printf "$(BOLD)=== Inception Service Status ===$(RESET)\n"
	@$(COMPOSE) ps

logs:
	@$(COMPOSE) logs -f

logs-nginx:
	@$(COMPOSE) logs -f nginx

logs-wordpress:
	@$(COMPOSE) logs -f wordpress

logs-mariadb:
	@$(COMPOSE) logs -f mariadb

health:
	@printf "$(CYAN)$(BOLD)=== Inception Health Check ===$(RESET)\n"
	@if [ -z "$(DOMAIN_NAME)" ]; then \
		printf "$(RED)Error: DOMAIN_NAME not found in $(ENV_FILE)$(RESET)\n"; exit 1; \
	fi
	@printf "1. Checking container health status:\n"
	@$(COMPOSE) ps --format "table {{.Name}}\t{{.Status}}\t{{.State}}"
	@printf "\n2. Testing HTTPS endpoint (https://$(DOMAIN_NAME)):\n"
	@if curl -k -s -o /dev/null -w "%%{http_code}" --connect-timeout 5 https://127.0.0.1 -H "Host: $(DOMAIN_NAME)" | grep -E '^(200|301|302)$$' >/dev/null; then \
		printf "   $(GREEN)✓ HTTPS responding with status code 200/30x!$(RESET)\n\n"; \
	else \
		printf "   $(YELLOW)! Waiting for services to finish bootstrapping, or check /etc/hosts via 'make hosts'$(RESET)\n\n"; \
	fi

hosts:
	@printf "$(CYAN)$(BOLD)=== DNS & /etc/hosts Configuration ===$(RESET)\n"
	@if grep -q "$(DOMAIN_NAME)" /etc/hosts 2>/dev/null; then \
		printf "$(GREEN)✓ /etc/hosts already contains $(DOMAIN_NAME)!$(RESET)\n"; \
	else \
		printf "$(YELLOW)! $(DOMAIN_NAME) is not yet mapped to 127.0.0.1 in /etc/hosts.$(RESET)\n"; \
		printf "Run the following command to add it:\n\n"; \
		printf "   $(BOLD)sudo sh -c 'echo \"127.0.0.1 $(DOMAIN_NAME)\" >> /etc/hosts'$(RESET)\n\n"; \
	fi

# ── Cleanup & Reset ───────────────────────────────────────────────────────────

clean: down

fclean: down
	@printf "$(YELLOW)$(BOLD)>>> Removing project containers, networks, images, and docker volumes...$(RESET)\n"
	-$(COMPOSE) down -v --rmi local
	@printf "$(GREEN)✓ Docker resources cleaned. Host persistent data under $(DATA_PATH) preserved.$(RESET)\n"
	@printf "  To remove host data as well, run: $(BOLD)make purge$(RESET)\n"

# Irreversible data destruction: requires explicit typed confirmation
purge: fclean
	@if [ -z "$(DATA_PATH)" ]; then \
		printf "$(RED)Error: DATA_PATH is undefined in $(ENV_FILE). Aborting.$(RESET)\n"; \
		exit 1; \
	fi
	@printf "$(RED)$(BOLD)WARNING: This will permanently delete all database and website data in:$(RESET)\n"
	@printf "   $(DATA_PATH)/mariadb\n"
	@printf "   $(DATA_PATH)/wordpress\n\n"
	@printf "Type $(RED)$(BOLD)delete$(RESET) to confirm: "; \
	read answer; \
	if [ "$$answer" = "delete" ]; then \
		rm -rf "$(DATA_PATH)/mariadb" "$(DATA_PATH)/wordpress"; \
		printf "$(GREEN)✓ Host data directories successfully purged.$(RESET)\n"; \
	else \
		printf "$(YELLOW)Purge cancelled. No files were removed.$(RESET)\n"; \
	fi

# ── Preparation & Setup ───────────────────────────────────────────────────────

dirs:
	@if [ -z "$(DATA_PATH)" ]; then \
		printf "$(RED)Error: DATA_PATH is not set in $(ENV_FILE)$(RESET)\n"; exit 1; \
	fi
	@mkdir -p "$(DATA_PATH)/mariadb" "$(DATA_PATH)/wordpress"

env: $(ENV_FILE)

$(ENV_FILE): $(ENV_TEMPLATE)
	@if [ -f $(ENV_FILE) ]; then \
		printf "$(YELLOW)$(ENV_FILE) already exists. Keeping existing credentials.$(RESET)\n"; \
	else \
		printf "$(CYAN)$(BOLD)>>> Generating $(ENV_FILE) with cryptographically secure random passwords...$(RESET)\n"; \
		umask 077; \
		DEFAULT_PATH=$$([ "$$(uname)" = "Darwin" ] && echo "$$HOME/data" || echo "/home/$$USER/data"); \
		awk -v dpath="$$DEFAULT_PATH" ' \
			/^DATA_PATH=/ { print "DATA_PATH=" dpath; next } \
			/^[A-Z_]*PASSWORD=$$/ { \
				cmd = "LC_ALL=C tr -dc A-Za-z0-9 </dev/urandom | head -c 24"; \
				cmd | getline pw; close(cmd); \
				split($$0, field, "="); print field[1] "=" pw; next \
			} \
			{ print } \
		' $(ENV_TEMPLATE) > $(ENV_FILE); \
		chmod 600 $(ENV_FILE); \
		printf "$(GREEN)✓ $(ENV_FILE) created with restricted 600 permissions.$(RESET)\n"; \
	fi

# ── Help & Documentation ──────────────────────────────────────────────────────

help:
	@printf "\n$(BOLD)$(CYAN)Inception Management Commands:$(RESET)\n"
	@printf "  $(GREEN)make$(RESET)               Build and launch the complete stack (alias for up)\n"
	@printf "  $(GREEN)make up$(RESET)            Start containers in detached background mode\n"
	@printf "  $(GREEN)make build$(RESET)         Build container images from Dockerfiles\n"
	@printf "  $(GREEN)make down$(RESET)          Stop and tear down containers and network\n"
	@printf "  $(GREEN)make stop / start$(RESET)  Pause / resume running containers\n"
	@printf "  $(GREEN)make restart$(RESET)       Restart all containers\n"
	@printf "  $(GREEN)make re$(RESET)            Full redeploy cycle (down + up)\n"
	@printf "  $(GREEN)make status / ps$(RESET)   Show container state, ports, and health status\n"
	@printf "  $(GREEN)make logs$(RESET)          Stream logs from all services in real time\n"
	@printf "  $(GREEN)make logs-<svc>$(RESET)    Stream logs from a single service (nginx, wordpress, mariadb)\n"
	@printf "  $(GREEN)make health$(RESET)        Run automated health check against HTTPS endpoint\n"
	@printf "  $(GREEN)make hosts$(RESET)         Check /etc/hosts for required local domain mapping\n"
	@printf "  $(GREEN)make clean$(RESET)         Tear down containers and networks\n"
	@printf "  $(GREEN)make fclean$(RESET)        Tear down containers, networks, images, and docker volumes\n"
	@printf "  $(GREEN)make purge$(RESET)         Wipe host persistent data folders after prompt confirmation\n"
	@printf "  $(GREEN)make env$(RESET)           Generate $(ENV_FILE) with strong random secrets\n\n"
