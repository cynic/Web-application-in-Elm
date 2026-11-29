# CbcData

The canonical Ecto/PostgreSQL data layer for the CBC portal.

## Responsibilities

- Ecto schemas and contexts for surveys, sites, locations, agents, and reference data
- Temporal political geography (`administrative_unit_versions` and
  `location_hierarchy_assignments`)
- Append-only audit logging
- Disk-backed file metadata and attachments
- Legacy-shaped JSON projections via `CbcData.Compat`

## Setup

From the umbrella root:

```sh
secretspec run -- mix ecto.setup -r CbcData.Repo
```

This creates and migrates the development database and loads idempotent seed
data. To reset it:

```sh
secretspec run -- mix ecto.reset -r CbcData.Repo
```

Tests use `cbc_test`:

```sh
secretspec run -- sh -c "MIX_ENV=test mix test"
```

Override `TEST_DATABASE_URL` if the test database is not on the local PostgreSQL
instance.

## Temporal geography

`location_hierarchy_assignments.valid_to == nil` means “to present”. A boundary
change closes the old assignment and opens a new one; historical surveys resolve
against the assignment valid on their survey date.

## File storage

`stored_files` holds metadata only. Bytes are written under
`CbcData.Files.storage_root/0`, which defaults to `apps/cbc_data/priv/uploads`
and can be overridden with the `:storage_root` application environment.
