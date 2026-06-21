# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

Everything runs in Docker via the `Makefile` — no local Ruby or MongoDB is required, only Docker. Prefer these over raw `bin/rails` invocations:

- `make setup` — one-time: build images, start the stack, seed data
- `make up` — start the app at http://localhost:3000 (`make logs` to follow output)
- `make test` — run the full test suite
- `make console` — Rails console; `make db-shell` — `mongosh` shell
- `make lint` / `make format` — RuboCop check / auto-correct
- `make ci` — full CI pipeline (`bin/ci`)
- `make reset` — wipe MongoDB and reseed
- `make clean` (containers + volumes) / `make nuke` (also removes built image) — start fresh
- Escape hatch for anything not wrapped: `make rails c="..."`, `make rake c="..."`, `make bundle c="..."`

Run a **single test** through the escape hatch, e.g. `make rails c="test test/models/patient_test.rb"` or with a line number `...patient_test.rb:12"`.

CI (`bin/ci`, see `config/ci.rb`) runs, in order: setup, RuboCop, bundler-audit, importmap audit, Brakeman, `bin/rails test`, `bin/rails test:system`, and a seed replant. System tests use Capybara + Selenium.

## Architecture

Rails 8 app for managing patient health records. Two distinct datastores are used simultaneously — this is the most important thing to understand:

- **MongoDB (Mongoid)** holds all *domain* data: `Patient`, `Assessment`, `Observation`. These models include `Mongoid::Document`, **not** ActiveRecord. Use Mongoid query/persistence APIs, not AR.
- **SQLite (Active Record)** backs only Rails *infrastructure*: Solid Queue (jobs), Solid Cache, and Solid Cable. See `config/database.yml`. App data never lives here.

### Domain model (`app/models/`)

```
Patient  ──has_many──>  Assessment  ──embeds_many──>  Observation
```

- `Observation` is **embedded** in `Assessment` (`embedded_in` / `embeds_many`), so observations are not a top-level collection and have no independent route/controller — they are edited through the assessment via `accepts_nested_attributes_for`.
- `Assessment belongs_to :patient` and is a normal referenced association (separate collection).

Routes are minimal (`config/routes.rb`): `patients` (index/show), `assessments` (show/edit/update), root → `home#index`. `PatientsController#index` does manual `skip`/`limit` pagination (10/page).

### Testing

`test/test_helper.rb` runs `Mongoid.purge!` in `setup` before every test (no transactional fixtures for Mongo) and parallelizes across processors. Be aware purge wipes the Mongo database between tests.

### Frontend

Hotwire (Turbo + Stimulus) with importmap-rails (no bundler/node build step) and Propshaft for assets.

## Active task

`FHM_CODING_TASK.md` specifies an in-progress feature: importing lab results from a simplified HL7 text format via web upload + a background job (Solid Queue), with find-or-create/update rules for Patient (by name+dob+sex_at_birth), Assessment (by reference within patient), and Observation (by code within assessment). Consult it before building import-related functionality.
