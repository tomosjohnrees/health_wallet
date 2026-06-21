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

## Added a `LabResultImport` model for the lab result upload workflow

A new Mongoid model (`app/models/lab_result_import.rb`) tracks each uploaded HL7
lab result file through its background import lifecycle, giving the UI a record to
report status against.

### Fields

| Field | Type | Notes |
|---|---|---|
| `original_filename` | String | Name of the uploaded file |
| `content` | String | Raw file contents to be parsed |
| `file_format` | String | Defaults to `hl7` |
| `status` | String | Defaults to `pending`; one of `pending`, `processing`, `completed`, `failed` |
| `error_message` | String | Reason recorded on failure |
| `patients_imported` | Integer | Defaults to `0` |
| `assessments_imported` | Integer | Defaults to `0` |
| `observations_imported` | Integer | Defaults to `0` |

It also includes `Mongoid::Timestamps` for `created_at` / `updated_at`.

### Behaviour

- `status` is validated for inclusion in `pending`/`processing`/`completed`/`failed`.
- Generated predicate methods: `pending?`, `processing?`, `completed?`, `failed?`.
- Status transition methods:
  - `start!` — moves to `processing` and clears any stale `error_message`.
  - `complete!(patients_imported:, assessments_imported:, observations_imported:)` —
    moves to `completed` and records the import counts (each defaulting to `0`).
  - `fail!(message)` — moves to `failed` and stores the reason.

### Tests

`test/models/lab_result_import_test.rb` covers defaults, status validation, and
each state transition, with one behaviour asserted per test.

## Added the background job that runs the import

A background job (`app/jobs/lab_result_import_job.rb`) drives an upload through its
import lifecycle, and a thin importer seam (`app/services/lab_result_importer.rb`)
marks where the parsing/record-creation logic will live.

### How it works

`LabResultImportJob` takes a `LabResultImport` id and:

1. looks the record up and calls `start!` (moving it to `processing`),
2. delegates the actual work to `LabResultImporter.call(import)`,
3. calls `complete!` with the counts the importer returns.

Any `StandardError` raised while importing is routed to `fail!`, so a data or
parsing problem is recorded on the record (the user-facing status) rather than
silently lost. Errors that are *not* `StandardError` — such as the seam's current
`NotImplementedError` — are intentionally left to surface loudly, since an
unbuilt collaborator is a programmer error, not a data error.

### The importer seam

`LabResultImporter.call(import)` currently raises `NotImplementedError`. It is the
single entry point the job depends on; the real HL7 parsing and find-or-create
rules for `Patient` / `Assessment` / `Observation` will be built behind it next.

### Tests

No job tests are included yet. With only the seam in place there is no observable
success or failure behaviour to assert — any test today would either stub the
importer (coupling to the call structure) or lean on the placeholder's exception
class. Behavioural tests will be added alongside the real importer: valid file
content → `completed` with records created and counts recorded; malformed content
→ `failed` with an `error_message`.

## Added the HL7 parser

A new service (`app/services/hl7_parser.rb`) turns the simplified HL7 lab-result
text into plain value objects for the importer to persist. It does **no**
database work — its single responsibility is format → value objects.

### How it works

`Hl7Parser.call(content)` splits the file into rows and groups them with
`slice_before`: a four-field row is a patient header and starts a block; the
three-field rows beneath it are that block's observations. Each block becomes a
`ParsedAssessment` carrying a `ParsedPatient` and a list of `ParsedObservation`.
There is no mutable cursor or line bookkeeping — the grouping reads top-down.

### Validation

As it builds value objects the parser also validates the input, raising
`Hl7Parser::ParseError` on:

- a file that does not start with a patient header,
- an observation row without exactly `code|result|units`,
- a non-numeric observation value,
- an invalid date of birth,
- an unrecognised sex code.

### Translating the wire format to domain values

Two HL7-specific encodings are normalised into the values the rest of the app
already uses, so imported records match and display consistently:

- **Date of birth** is parsed into a `Date`.
- **Sex** is mapped from the HL7 Administrative Sex code to the domain value
  (`M`→`Male`, `F`→`Female`, `A`→`Ambiguous`, `N`→`Not applicable`, `O`→`Other`,
  `U`→`Unknown`). This matters because `Patient` is matched on
  name + dob + `sex_at_birth`; without the mapping an HL7 `"M"` would never match
  an existing `"Male"` patient and would create a duplicate.

Observation **names are not** the parser's concern — see the model change below.

### Tests

`test/services/hl7_parser_test.rb` covers, one behaviour per test: header/
observation grouping, field extraction, type coercion, the sex mapping (including
an unrecognised code), and each validation failure.

## Moved the LOINC code→name mapping onto `Observation`

The observation **name** is a pure function of its LOINC **code**, so storing it
was duplication — the same mapping lived denormalised on every document, again in
the seeds, and would have lived a third time in the parser.

- `Observation` now owns the `LOINC_NAMES` table and **derives** `name` from
  `code` (`app/models/observation.rb`); the stored `name` field was removed.
- `db/seeds.rb` no longer sets `name` (the now-redundant key was dropped).
- The parser no longer carries a name on `ParsedObservation`; it produces only
  `code` / `value` / `units` and leaves naming to the model.

The const is the single source of truth — it is also needed at import time,
before any record exists, which a database lookup could not provide. Views that
read `observation.name` are unaffected since it is now a method.
