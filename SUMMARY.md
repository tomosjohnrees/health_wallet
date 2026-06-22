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

## Implemented the importer and made parsing format-agnostic

The `LabResultImporter` seam (previously `raise NotImplementedError`) was filled
in, and the parser was reshaped so new file formats can be added without touching
the importer.

### The importer

`LabResultImporter.call(import)` (`app/services/lab_result_importer.rb`) parses
the import's `content` and applies the find-or-create/update rules from the task
spec:

- **Patient** — `find_or_create_by!` on `name` + `dob` + `sex_at_birth`.
- **Assessment** — `find_or_create_by!` on `reference`, scoped to the patient's
  `assessments`.
- **Observation** — `find_or_initialize_by(code:)` on the assessment's embedded
  observations, then `assign_attributes(value:, units:)`, so an existing code is
  updated in place rather than duplicated; the assessment is saved once per entry.

It returns `{ patients_imported:, assessments_imported:, observations_imported: }`,
which the job feeds straight into `complete!`. Patient ids are tracked in a `Set`
so a patient repeated across entries in one file is counted once. The per-entry
private method is named `import_assessment` (not `import`) to make clear it
handles a single parsed entry, not the whole file.

The work is **not** wrapped in a transaction. Parsing/validation runs fully before
any write (so a malformed file never produces partial data), and every write is
idempotent by natural key (so a re-upload reconciles cleanly). The dev MongoDB is
also a standalone node, which cannot run multi-document transactions anyway.

### Format-agnostic parser namespace

Parsers now live under a `LabResultParser` namespace and are resolved by
convention from `file_format`:

- `app/services/lab_result_parser.rb` owns the **shared contract** — the
  `Patient` / `Observation` / `Assessment` value-object structs (moved out of the
  HL7 class), the `ParseError` / `UnsupportedFormat` errors, and a
  `LabResultParser.resolve(format)` lookup that maps e.g. `"hl7"` →
  `LabResultParser::Hl7` via `const_get(format.camelize, false)`. The
  `inherit: false` keeps the lookup scoped to the namespace, and an unknown format
  raises `UnsupportedFormat` (which the job records as `failed`).
- `app/services/lab_result_parser/hl7.rb` is the HL7 implementation
  (renamed from `Hl7Parser` to `LabResultParser::Hl7`), producing the shared
  structs. Its behaviour and validation are unchanged from the parser section
  above.
- `LabResultImporter#parser` is just `LabResultParser.resolve(@import.file_format)`
  — it carries no per-format knowledge.

**Adding a format is now purely additive:** drop a new
`app/services/lab_result_parser/<format>.rb` whose `.call(content)` returns the
shared `Assessment` structs, and set `file_format` accordingly. No registry edit,
no importer change.

### Tests

- `test/services/lab_result_importer_test.rb` covers record creation,
  patient/assessment reuse across re-imports, in-place observation update by code,
  the returned counts, invalid content raising `ParseError`, and an unsupported
  `file_format` raising `UnsupportedFormat`.
- The HL7 parser tests moved to `test/services/lab_result_parser/hl7_test.rb`
  (`LabResultParser::Hl7`), with no change to the scenarios covered.

## Fixed flaky parallel tests by isolating Mongo databases per worker

`make test` was failing intermittently with `nil` records, inflated counts, and
spurious `404`s. The cause was a parallel-testing data race: `test_helper.rb`
runs `parallelize(workers: :number_of_processors)`, but every worker process
shared the single `health_wallet_test` Mongo database. Active Record gives each
worker its own database automatically — Mongoid does not — so one worker's
`Mongoid.purge!` (run in `setup` before each test) wiped data another worker had
just written.

The fix gives each worker its own database in `test/test_helper.rb`:

```ruby
parallelize_setup do |worker|
  config = Mongoid.clients[:default]
  Mongoid::Config.override_database("#{config[:database]}_#{worker}")
end
```

Each forked worker now talks to `health_wallet_test_0`, `_1`, etc., so a
`purge!` in one worker can never affect another's data. The importer and
controller code were correct as-is.

## Added web UI for lab result imports (CRUD pages)

The HL7 import feature previously had a model, job, importer, and parser but no
way to drive it from the browser. Added a `lab_result_imports` resource so users
can upload files and track import status.

### Routes

```ruby
resources :lab_result_imports, only: [ :index, :new, :create, :show ]
```

Read + create only — there is intentionally no edit/destroy, since an import is a
fire-and-forget record of an upload.

### Controller (`app/controllers/lab_result_imports_controller.rb`)

- `index` — all imports, newest first.
- `new` / `create` — `create` builds a `LabResultImport` from the uploaded file,
  and on success enqueues `LabResultImportJob` (the existing background job) and
  redirects to the import. On failure it re-renders the form with `422`.
- `show` — a single import's status and result counts.

The controller is deliberately skinny — it builds the model, branches on `save`,
and enqueues the job. All file handling and validation live in the model.

### Views (`app/views/lab_result_imports/`)

- `index` — a table of imports with a colored status badge
  (pending / processing / completed / failed) and the patients / assessments /
  observations counts.
- `new` — a file upload form with a format hint and error display.
- `show` — status badge, failure message when failed, and a summary grid of
  counts. It **auto-refreshes every 2s while the import is pending/processing**
  (via a `<meta http-equiv="refresh">` in `:head`) so the user sees the
  background job's progress, then stops once the import is completed or failed.

A `lab_result_imports.css` stylesheet (using the existing design tokens) was
added and linked in the layout, and an "Import Lab Results" link was added to the
home page.

### Model owns file handling and validation

Rather than have the controller pull `original_filename`/`content` off the
uploaded file and hand-roll an error, `LabResultImport` does it:

```ruby
validate :file_must_be_present

def file=(upload)
  return if upload.blank?
  self.original_filename = upload.original_filename
  self.content = upload.read
end

private

def file_must_be_present
  errors.add(:base, "Please choose a file to upload.") if content.blank?
end
```

The controller just passes `file: params[:file]` to `new`. The error is added to
`:base` so the form shows a clean "Please choose a file to upload." with no
attribute-name prefix.

### Tests

- `test/controllers/lab_result_imports_controller_test.rb` covers index, new,
  create (asserting the file is stored and `LabResultImportJob` is enqueued),
  create-without-a-file re-rendering the form with `422`, and show.
- `test/fixtures/files/sample_hl7.txt` is the upload fixture, exercised via
  `fixture_file_upload`.

## Enforced the LOINC allow-list and reported skipped observations

The spec says observations "should be created **if present in the following
list**" of LOINC codes. Previously the importer created an observation for any
code; now it only creates/updates codes it recognises, and reports the ones it
dropped so the skip is never silent.

### Allow-list

- `Observation.known_code?(code)` is the single membership check, keeping the
  LOINC table the model already owns (`LOINC_NAMES`) as the source of truth.
- `LabResultImporter#upsert_observation` returns early for an unknown code, so it
  is neither stored nor counted as imported. Every stored observation now has a
  derivable `name`.

### Skip feedback

- `LabResultImport` gains `observations_skipped` (Integer, default `0`) and
  `skipped_codes` (Array, default `[]`); `complete!` records both.
- The importer counts every skipped row in `observations_skipped` and collects
  the **distinct** unrecognised codes in `skipped_codes` (a `Set`), returning
  both alongside the existing counts.
- The show page adds an "Observations skipped" tile and, when any were dropped,
  an "Unrecognised codes: …" note; the index gains a "Skipped" column.

### Tests

- Importer: unknown codes are skipped, not counted, imported alongside known
  ones, counted in `observations_skipped`, and listed once in `skipped_codes`.
- Model: `known_code?` recognition, the new defaults, and `complete!` recording
  `observations_skipped` / `skipped_codes`.

## Fixed the broken file upload and guarded it with a system test

Uploading a file through the web form failed in two ways. First it reported
"Please choose a file to upload." even when a file was selected; once that was
fixed, saving the import raised `Encoding::UndefinedConversionError`. Both are
now fixed and covered by a browser-driven system test that reproduces each
regression if reintroduced.

### Upload form was not multipart

- The `new` form built its file field with `file_field_tag` (a standalone tag,
  not the form builder), so Rails could not auto-detect the file input and the
  form submitted as `application/x-www-form-urlencoded`. In that encoding the
  browser never sends the file's contents, so `params[:file]` arrived empty,
  `content` stayed blank, and the `file_must_be_present` validation fired.
- Adding `multipart: true` to `form_with` renders
  `enctype="multipart/form-data"`, so the file bytes are uploaded and
  `params[:file]` arrives as an `ActionDispatch::Http::UploadedFile`.

### Uploaded content was tagged as binary

- `ActionDispatch::Http::UploadedFile#read` returns bytes tagged `ASCII-8BIT`.
  Persisting that string to BSON requires UTF-8, and transcoding a raw `\xC2`
  byte from `ASCII-8BIT` to `UTF-8` is undefined, so `@import.save` raised
  `Encoding::UndefinedConversionError`.
- `LabResultImport#file=` now applies `force_encoding(Encoding::UTF_8)`, which
  relabels the already-UTF-8 bytes without transcoding them, so multi-byte
  sequences (e.g. `°`) are stored correctly.

### System test

- `test/system/lab_result_imports_test.rb` drives a real headless browser:
  it visits the form, attaches a fixture, uploads, runs the enqueued
  `LabResultImportJob`, and asserts the show page reaches "Completed" with two
  observations imported. Assertions read user-visible text and the description
  list's term/value relationship rather than CSS classes.
- `test/fixtures/files/sample_hl7_utf8.txt` deliberately contains a non-ASCII
  byte (`°` in `°C`) so the binary-encoding path is exercised; both LOINC codes
  it uses are on the allow-list, so the import completes cleanly.
- The existing controller test missed both bugs because `fixture_file_upload`
  posts a hand-built multipart request, bypassing the rendered form.

### Test infrastructure

- `Dockerfile.dev` installs `chromium` and `chromium-driver`; the slim Ruby
  image had no browser, so `bin/rails test:system` (run in CI) was previously
  vacuous.
- `test/application_system_test_case.rb` points Selenium at `/usr/bin/chromium`
  and adds `--no-sandbox`, `--disable-dev-shm-usage`, and `--disable-gpu`, which
  headless Chrome needs to run as root inside the container.

## Backstopped the parser's invariants with model validations

The HL7 parser enforced rules (valid dob, known sex code, numeric value) and the
importer enforced the LOINC allow-list, but the **models** themselves accepted
anything. A record created outside the import path — seeds, the console, a future
controller, the assessment edit form — could persist data the parser would have
rejected. The domain invariants now live on the models too, so the parser/importer
checks are a first line of defence rather than the only one.

### `Observation`

```ruby
validates :code, inclusion: { in: LOINC_NAMES.keys }
validates :value, presence: true, numericality: true
```

The allow-list the importer already consults (`LOINC_NAMES`) is now also the
model's own rule, so an unknown code cannot be stored by any path. The importer is
unchanged: it still pre-filters with `known_code?` and *skips + reports* unknown
codes, so the validation never fires during a normal import — it only guards the
other paths. `value` must be a real number, mirroring the parser's `Float()` coercion.

### `Patient`

```ruby
SEXES_AT_BIRTH = [ "Male", "Female", "Ambiguous", "Not applicable", "Other", "Unknown" ].freeze
validates :name, presence: true
validates :dob, presence: true
validates :sex_at_birth, inclusion: { in: SEXES_AT_BIRTH }
```

`Patient` now owns the canonical set of valid `sex_at_birth` **values**, while the
HL7 code→value mapping (`"M" => "Male"`) stays in the parser as a format-specific
encoding detail. If the two ever drift apart, the inclusion validation is what
catches it.

### `Assessment`

```ruby
validates :patient, presence: true
validates :reference, presence: true
```

`reference` is the natural key the importer dedupes on
(`find_or_create_by(reference:)`) and every assessment has an owning patient; both
were previously undefended. `date` is intentionally **not** validated — the HL7
parser never sets it, so requiring it would break imports.

### Tests

Each model test file gains one-behaviour-per-test coverage for the new
validations: a missing name / dob and an unknown sex on `Patient`; an unknown
LOINC code and a missing value on `Observation`; a missing patient and a missing
reference on `Assessment`. The full suite (85 tests) and RuboCop stay green; seeds
and existing flows already used valid values, so nothing regressed.
