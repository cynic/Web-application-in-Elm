# MongoDB Removal Plan

## Goal

Remove MongoDB, GridFS, BSON, the MongoDB driver, and the SQL/Mongo backend
switch. PostgreSQL becomes the only data store, while the existing Phoenix + Elm
API and page contracts remain intact.

The current MongoDB instance is empty: no surveys, sites, GridFS files, or other
application data. There is therefore no data-preservation blocker. The work is
entirely about porting the remaining write and import paths before removing the
Mongo runtime.

## Rules for every slice

- Keep the existing JSON/API shapes unchanged.
- One focused commit per slice.
- Add or update tests in the same slice as the code.
- Write through `cbc_data` contexts; do not write `CbcData.Repo` directly from
  controllers.
- Every new write goes through `Ecto.Multi` and produces an audit event.
- Keep the Mongo branch working until the slice that removes it, unless the
  feature is explicitly disabled.
- A slice is complete only when its tests pass and its acceptance checks pass.

## Current state

| Area | Status |
|---|---|
| Read paths | SQL compatibility layer |
| Survey creation / upload | SQL + disk storage |
| CSV upload | SQL |
| Document edit/delete/attachments | SQL + disk storage |
| Excel migration | SQL staging/ETL |
| Historical Drive photos | SQL metadata + disk storage |
| Mongo runtime/service/config | Removed |
| Mongo data | Empty |

---

## Slice 1 — Survey creation and attachments

**Goal:** New survey submissions write to the normalized SQL schema and store
uploads on disk.

### Checklist

- [x] Add a `CbcData.Surveys.create_from_legacy_params/3` adapter that maps the
      existing upload form parameters into:
  - `site_surveys`
  - `locations` / `sites` (resolve or create, with pending status)
  - `weed_surveys` and the appropriate weed/agent reference rows
  - `other_weeds_present`
  - `attachments` for photos and publications
- [x] Map the form date (`MM/DD/YYYY`) to `surveyed_on` and preserve the legacy
      `surveyId` where supplied.
- [x] Set `created_by` / `updated_by` from the session profile and `source` to
      `web`.
- [x] Store photos and PDFs with `CbcData.Files.store/3` and
      `CbcData.Files.attach/5`.
- [x] Preserve the upload response shape:
      `{"status":"success","id":"<id>"}`.
- [x] Branch `PageController.upload/2` on `FluffyWeb.DataBackend` so Mongo
      remains a fallback until the removal slice.
- [x] Add tests for:
  - valid upload creates the expected normalized rows and attachments
  - audit rows for each write
  - invalid date/coordinate input is rejected
  - unknown location/site resolution is recorded rather than silently guessed
  - uploaded files are read back from disk
- [x] Commit: `Port survey creation to Ecto and disk storage`

> Note: the current upload form has no percentage-cover/damage fields, so
> `coverage_estimates` will be populated by CSV/ETL rather than this form.

**Acceptance:** A form submission through `/uploading` creates SQL records and
attachments; no new Mongo document is required when the SQL backend is active.

---

## Slice 1.5 — Schema revision and survey-form contract

**Goal:** Align the schema and forms with the actual CBC workbook before
continuing with edit/delete and ETL work.

See `docs/data-issues.md` for the issue register and prevalence data.

### Priorities from CBC

- Site inspection is a core form: locality, date, and weed presence/absence.
- `SurveyWeedAgent` is a core source: weed observations with biocontrol agent
  codes.
- `SurveyControlAgents` is preserved as a survey-level agent link unless CBC
  confirms it is redundant.
- `Locations`, `Municipalities`, `Districts`, `Regions`, `Countries`,
  `Continents`, and `Projects` are not data-entry sources. Keep the hierarchy
  internal for reporting and historical boundaries, but do not expose it in the
  UI.

### Checklist

- [x] Add `site_inspections` and `site_inspection_weeds` with explicit
      `present` / `absent` / `not_recorded` status.
- [x] Allow an optional PostGIS point on Sites.
- [x] Add site and location metadata fields required by the workbook.
- [x] Add `site_surveys.data_capturer` and `legacy_site_id`.
- [x] Allow coverage estimates to preserve raw/bounded source values.
- [x] Add `weed_survey_agents` and `legacy_swaid`.
- [x] Add `site_survey_agents.legacy_link_id`.
- [x] Add `agents.code` and `agents.legacy_control_agent_id`.
- [x] Add site hierarchy codes (`legacy_country_id`, `legacy_region_id`,
      `legacy_municipality_id`, `qdgc`) without exposing a hierarchy form.
- [x] Add release year and legacy agent/contact fields to agent releases.
- [x] Add per-plant scars, mines, mite/mirid damage, and raw damage notes.
- [x] Add WH survey notes and quadrat numbers.
- [x] Add agent-presence booleans and pathogen names.
- [x] Add photo caption/source metadata and legacy image numbers.
- [x] Add survey protocols, weed/agent protocol references, and aliases.
- [x] Add shared form components, tabbed form shell, site-inspection form, and
      survey weeds/agents form.
- [x] Add water-hyacinth, agent-release, and site-administration forms.
- [x] Add controlled site, weed, and agent selectors backed by reference data
      and agent codes.
- [x] Add server-side validation and adapter tests for the core forms.
- [x] Add server-side validation and adapter tests for the remaining forms.
- [x] Add photo attachments to surveys, site inspections, and agent releases.
- [x] Commit the schema revision.
- [x] Commit the core form-contract implementation.
- [x] Commit the remaining forms.

**Acceptance:** New forms capture the fields needed by the normalized schema,
support explicit weed absence, use controlled reference data, and preserve the
workbook’s legacy distinctions without forcing legacy fields into new forms.

---

## Slice 2 — Document edit, delete, and attachment updates

**Goal:** SQL records can be managed from the existing document page.

### Checklist

- [x] Add context writes:
  - `CbcData.Surveys.update_site_survey/3`
  - `CbcData.Surveys.delete_site_survey/2`
  - `CbcData.Files.append_attachments/3`
- [x] Map editable legacy fields to normalized fields and explicitly reject or
      ignore unknown/unsafe fields.
- [x] Reset `approved`, `approved_by`, and `approved_at` on edits, preserving the
      current approval workflow.
- [x] Preserve owner/admin authorization using `created_by`/`updated_by` and the
      existing session role.
- [x] Audit updates, approvals, attachment additions, and deletes.
- [x] Branch `MongoDBController.update_document/2` and
      `delete_document/2` on the backend.
- [x] Re-enable `can_edit` for SQL documents when the user is an owner or admin.
- [x] Decide and implement delete semantics:
  - attachment metadata is removed
  - stored bytes are removed only when no other attachment references them
- [x] Add tests for:
  - owner edit
  - admin edit
  - non-owner rejection
  - approval reset after edit
  - delete and attachment cleanup
  - audit trail
- [x] Commit: `Port document editing and deletion to Ecto`

**Acceptance:** SQL survey/document records can be edited and deleted from the
existing UI, with approval and audit behavior preserved.

---

## Slice 3 — CSV upload

**Goal:** CSV uploads write to SQL tables instead of Mongo collections.

### Checklist

- [x] Add a SQL CSV import context, e.g. `CbcData.CSV`.
- [x] Reuse the existing header normalization and identifier rules where they
      still make sense.
- [x] Define supported collections and their SQL destinations:
  - Surveys
  - Locations / Sites
  - Implementers
  - WeedNames
  - ControlAgents
  - SurveyWeedAgent / SurveyControlAgents
  - SiteInspections / SiteInspectionWeeds
- [ ] Add CSV support for Programs / BAR and the WH measurement sheets.
- [x] Implement idempotent upserts using legacy identifiers.
- [x] Validate duplicate identities within the file and against the database.
- [x] Return the existing success/error response shapes.
- [x] Audit imports with `source: "import"`.
- [x] Add tests for:
  - insert
  - update
  - rerun is idempotent
  - duplicate identity rejection
  - invalid identifier rejection
  - audit rows
- [x] Commit: `Port CSV uploads to Ecto`

**Acceptance:** The CSV upload page works against SQL for the supported
collections, with clear errors for unsupported collections.

---

## Slice 4 — Excel migration / ETL into SQL

**Goal:** The CBC workbook import becomes the first real ETL path into the new
schema, replacing the Mongo importer.

### Checklist

- [x] Add staging migrations:
  - `import_batches`
  - `staged_records` with source, sheet, row number, raw JSONB, status, errors
- [x] Move or wrap the workbook reader as `CbcData.Import.Workbook`.
- [x] Keep validation separate from import and make it read-only.
- [x] Map workbook sheets to SQL tables:
  - Survey images metadata is skipped for now.
  - Surveys
  - SiteInspections / SiteInspectionWeeds
  - Locations / Sites
  - WeedNames / ControlAgents / SurveyControlAgents / SurveyWeedAgent
  - Implementers
- [ ] Map the remaining sheets:
  - Municipalities / Districts / Regions / Countries / Continents
  - WHMeasurements / WHMeasurementsReadings
  - BAR
  - SurveyImages metadata
- [x] Quarantine unresolved or conflicting site IDs instead of guessing.
- [x] Produce a validation/reconciliation report, including:
  - unresolved legacy site IDs
  - duplicate identities
  - unsupported sheets
  - rows that cannot be mapped
- [x] Make imports idempotent by legacy identifier and batch.
- [x] Audit every imported row with `source: "etl"` and the batch ID.
- [x] Branch the Mongo importer in `MigrationController` to the SQL importer.
- [x] Add tests for:
  - validation without writes
  - successful import
  - rerun without duplicates
  - conflict/quarantine report
  - audit rows
- [x] Commit: `Add SQL workbook migration and staging tables`

**Acceptance:** The admin migration page validates and imports a workbook into
PostgreSQL, produces a conflict report, and never writes to Mongo.

---

## Slice 5 — Historical Drive photo import to disk

**Goal:** The historical photo importer uses `stored_files` and attachments
instead of GridFS.

### Checklist

- [x] Replace GridFS upload calls with `CbcData.Files.store/3`.
- [x] Store the Drive file ID and source metadata in `stored_files`.
- [x] Resolve existing imports by Drive file ID instead of GridFS ObjectId.
- [x] Attach imported files to the correct survey records.
- [x] Preserve the existing counts:
  - linked records
  - imported
  - reused
  - failed
  - unresolved
- [x] Mock Google Drive HTTP calls in tests; do not hit the live API.
- [x] Add tests for:
  - import
  - reuse
  - failure/error reporting
  - missing or duplicate source records
- [x] Commit: `Move historical photo import from GridFS to disk storage`

**Acceptance:** Historical photos are imported and served from
`CbcData.Files`; no GridFS is involved.

---

## Slice 6 — Remove the Mongo runtime and fallback

**Goal:** Delete MongoDB, GridFS, BSON, the Mongo driver, and the backend switch.

### Checklist

- [x] Record the final Mongo state and take an empty `mongodump`/count snapshot
      for the migration record. The prior audit found no application data, and
      the legacy service was verified empty before removal; no dump is needed.
- [x] Remove Mongo branches from:
  - `MongoDBController`
  - `QueryController`
  - `PageController`
  - `ControllerHelpers`
- [x] Remove the `CBC_DATA_BACKEND` config and `FluffyWeb.DataBackend`.
- [x] Remove `WaterWeeds.MongoDBClient`, GridFS code, BSON encoders, and the
      Mongo client child from `WaterWeeds.Application`.
- [x] Remove `MONGODB_URL` from:
  - `secretspec.toml`
  - `.env.example`
  - local `.env`
  - `config/runtime.exs`
- [x] Remove `mongodb_driver` and related BSON/GridFS dependencies.
- [x] Remove `services.mongodb` from `devenv.nix`.
- [x] Retire the Mongo-only `water_weeds` application code:
  - keep reusable workbook parsing/normalization utilities
  - remove the Mongo client, importer, and Mongo application child
- [x] Update `README.md` and `apps/cbc_data/README.md`.
- [x] Verify no remaining source references:
      `MongoDBClient`, `Mongo.`, `GridFs`, `BSON`, `mongodb_driver`,
      `MONGODB_URL`, `CBC_DATA_BACKEND`.
- [x] Commit: `Remove MongoDB and the legacy backend`

The legacy `FluffyWeb.MongoDBController` module and `/Mongodb/...` API routes
remain as compatibility names for the existing Elm clients. They contain no
Mongo client, GridFS, BSON, or backend-switch code.

**Acceptance:** `grep` finds no Mongo runtime references outside historical
documentation, `mix deps.get` has no Mongo packages, and `devenv up` starts only
PostgreSQL and Phoenix.

---

## Slice 7 — Final regression and clean bootstrap

### Checklist

- [ ] Drop and recreate both development and test databases from migrations.
- [ ] Run seeds twice and confirm idempotency.
- [ ] Exercise:
  - Google login
  - survey creation with photos and publications
  - survey details
  - document edit/delete
  - approval
  - CSV upload
  - workbook validation/import
  - image/publication serving
- [ ] Run the complete test suite.
- [ ] Confirm `devenv up` has no MongoDB process.
- [ ] Update the plan checkboxes and close the removal plan.
- [ ] Commit final fixes/docs.

---

## Roadmap follow-up — application navigation

**Not part of the Mongo removal, but should be addressed after the data work.**

- [ ] Add a clear, obvious route from the homepage and/or main menu to every
      major function:
  - data entry forms
  - CSV upload
  - survey records and detail pages
  - sites/locations
  - approvals/admin tools
  - help and publishing resources
- [ ] Make the navigation reflect role-based access rather than hiding features
      silently.
- [ ] Add smoke tests for the main navigation paths.

---

## Tests we will add as we go

- `cbc_data` context tests for every new write path
- `cbc_data` constraint/audit tests for invalid input and deleted data
- `fluffy_web` controller tests for upload, edit, delete, approval, CSV, and
  migration endpoints
- Mocked Drive responses for historical photo import
- Import validation/rerun/conflict tests
- A final smoke test that the app boots and serves the main pages with Mongo
  stopped

## Completion criteria

- [ ] SQL is the only data store.
- [ ] No Mongo/GridFS/BSON references remain in application code or config.
- [ ] No Mongo dependency or devenv service remains.
- [ ] Existing pages and API response shapes still work.
- [ ] New data entry, editing, CSV, and workbook import all work against SQL.
- [ ] Full test suite passes.
- [ ] Fresh database setup and seeding work from scratch.
