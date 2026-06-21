# Summary of Changes

## Added a `Makefile` as a Docker-based task runner

A `Makefile` was added so engineers can run every common task through simple
`make` commands without needing to know how the app is wired together.

### Goal

An engineer should **not** need to be aware of the underlying infrastructure —
MongoDB (Mongoid), SQLite (Active Record / Solid Queue / Cache / Cable), or how
the Docker services fit together. The only prerequisite is **Docker**; no local
Ruby or MongoDB installation is required.

### How it works

- Every command runs inside Docker via `docker compose`.
- One-off commands (tests, console, seeds, etc.) use
  `docker compose run --rm web …`. Because the `web` service declares
  `depends_on: mongo`, **MongoDB is started automatically** before each command,
  so nobody has to start a database by hand.
- The `web` container already sets `MONGODB_HOST=mongo`, so all DB wiring is
  handled by the container, not the engineer.
- The Makefile auto-detects `docker compose` (v2) vs `docker-compose` (v1).
- `make help` is the default target and self-documents from inline `##` comments.

### Available commands

| Command | Description |
|---|---|
| `make setup` | One-time: build images, start the stack, seed data |
| `make build` | Build the Docker images |
| `make up` / `make start` | Start the app at http://localhost:3000 |
| `make stop` | Stop services (keeps data) |
| `make down` | Stop and remove containers (keeps data volumes) |
| `make restart` | Restart the whole stack |
| `make status` | Show service status |
| `make logs` | Follow application logs |
| `make seed` | Load sample data |
| `make reset` | Wipe the database and reseed |
| `make console` | Open a Rails console |
| `make shell` | Open a bash shell in the app container |
| `make db-shell` | Open a MongoDB shell |
| `make test` | Run the test suite |
| `make lint` / `make format` | Run / auto-correct RuboCop |
| `make security` | Run Brakeman + bundler-audit |
| `make ci` | Run the full CI pipeline |
| `make rails c="…"` | Run an arbitrary rails command |
| `make rake c="…"` | Run an arbitrary rake task |
| `make bundle c="…"` | Run an arbitrary bundler command |

### Cleanup commands

Two scopes are provided depending on how clean a slate you want:

| Command | Description |
|---|---|
| `make clean` | Stop everything and delete data volumes (keeps built images for a fast rebuild) |
| `make nuke` | Delete **all** project Docker artifacts — containers, volumes, the locally built image, networks, and orphans — for a completely fresh start |

`make nuke` is intentionally project-scoped: it runs
`docker compose down -v --rmi local --remove-orphans` and will **not** touch
unrelated Docker images or containers on your machine.
