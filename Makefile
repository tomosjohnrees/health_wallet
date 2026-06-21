# Health Wallet — developer task runner
#
# Everything runs in Docker. The only thing you need installed is Docker.
# You don't need Ruby, MongoDB, or anything else on your machine.
#
# Common commands:
#
#   make setup     # one-time: build images, start the stack, seed data
#   make up        # start the app at http://localhost:3000
#   make test      # run the test suite
#   make console   # open a Rails console
#   make down      # stop everything
#
# Every command starts its dependencies (the database) automatically, so you
# never have to think about MongoDB, SQLite, or how the services fit together.

SHELL := /bin/bash
.DEFAULT_GOAL := help

# Pick whichever Docker Compose is available (v2 "docker compose" or v1).
COMPOSE := $(shell if docker compose version >/dev/null 2>&1; then echo "docker compose"; else echo "docker-compose"; fi)

# Run a one-off command in a fresh "web" container (with the DB available),
# removing it afterwards. Used for tests, console, rails/rake tasks, etc.
RUN := $(COMPOSE) run --rm web

.PHONY: help setup build up start stop down restart clean nuke status logs \
        console seed reset test lint format security ci \
        rails rake bundle shell db-shell

## ---------------------------------------------------------------------------
## Help
## ---------------------------------------------------------------------------

help: ## Show this help
	@echo "Health Wallet — available commands (all run in Docker):"
	@echo ""
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) \
		| awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-12s\033[0m %s\n", $$1, $$2}'
	@echo ""

## ---------------------------------------------------------------------------
## Everyday workflow
## ---------------------------------------------------------------------------

setup: build up seed ## One-time setup: build images, start the stack, seed data
	@echo "✅ Setup complete. App running at http://localhost:3000"

build: ## Build the Docker images
	@$(COMPOSE) build

up: ## Start the app in the background (http://localhost:3000)
	@$(COMPOSE) up -d
	@echo "✅ App running at http://localhost:3000  (use 'make logs' to follow output)"

start: up ## Alias for 'make up'

stop: ## Stop the running services (keeps data)
	@$(COMPOSE) stop

down: ## Stop and remove the containers (keeps data volumes)
	@$(COMPOSE) down

restart: down up ## Restart the whole stack

clean: ## Stop everything and delete data volumes (full reset)
	@$(COMPOSE) down -v
	@echo "✅ Containers and data volumes removed."

nuke: ## Delete ALL docker artifacts for this project (containers, volumes, images, networks) to start completely fresh
	@$(COMPOSE) down -v --rmi local --remove-orphans
	@echo "✅ Everything removed. Run 'make setup' to start fresh."

status: ## Show the status of all services
	@$(COMPOSE) ps

logs: ## Follow application logs
	@$(COMPOSE) logs -f web

## ---------------------------------------------------------------------------
## Data & interaction
## ---------------------------------------------------------------------------

seed: ## Load sample data into the database
	@$(RUN) bin/rails db:seed

reset: ## Wipe the database and reload sample data
	@$(RUN) bin/rails runner 'Mongoid::Clients.default.database.drop'
	@$(RUN) bin/rails db:seed
	@echo "✅ Database reset and reseeded."

console: ## Open a Rails console
	@$(RUN) bin/rails console

shell: ## Open a bash shell inside the app container
	@$(RUN) bash

db-shell: ## Open a MongoDB shell
	@$(COMPOSE) up -d mongo
	@$(COMPOSE) exec mongo mongosh

## ---------------------------------------------------------------------------
## Quality & CI
## ---------------------------------------------------------------------------

test: ## Run the test suite
	@$(RUN) bin/rails test

lint: ## Run RuboCop
	@$(RUN) bin/rubocop

format: ## Auto-correct style issues with RuboCop
	@$(RUN) bin/rubocop -a

security: ## Run security scanners (Brakeman + bundler-audit)
	@$(RUN) bin/brakeman --no-pager
	@$(RUN) bin/bundler-audit --update

ci: ## Run the full CI pipeline
	@$(RUN) bin/ci

## ---------------------------------------------------------------------------
## Escape hatches — run an arbitrary command in the app container
## ---------------------------------------------------------------------------

rails: ## Run a rails command, e.g. make rails c="routes"
	@$(RUN) bin/rails $(c)

rake: ## Run a rake task, e.g. make rake c="db:seed"
	@$(RUN) bin/rake $(c)

bundle: ## Run a bundler command, e.g. make bundle c="install"
	@$(RUN) bundle $(c)
