# CBC Data Portal

Phoenix/Elixir application that serves precompiled Elm applications, backed by
PostgreSQL, PostGIS, Ecto, and disk-backed files.

## Development environment

The environment is provided by [devenv](https://devenv.sh/) and includes:

- PostgreSQL 18 with PostGIS on port 5433
- Elixir 1.20.5 on Erlang/OTP 28
- Phoenix 1.8.17
- Node.js 26 (LTS)
- Elm

### First-time setup

```sh
cp .env.example .env
# Edit .env: replace YOUR_USER and fill in the Google OAuth client ID, secret,
# and redirect URI. The redirect URI must match the Google console entry.
devenv shell
mix deps.get
mix assets.setup
mix assets.build
secretspec run -- mix ecto.setup -r CbcData.Repo
devenv up
```

`devenv up` starts PostgreSQL and Phoenix. The application is then available at
<http://localhost:4000>.

PostgreSQL must be running before `mix test`. Start it in the background with
`devenv up -d`, or run `devenv up` in another terminal.

The local OAuth callback is `http://localhost:4000/auth/google/callback`.

Secrets are managed by [SecretSpec](https://secretspec.dev/). The tracked
`secretspec.toml` declares the secrets the application needs; `.env` is
gitignored. Commands that need secrets should run through SecretSpec:

```sh
secretspec run -- mix test
secretspec run -- mix ecto.migrate
```

### Database

PostgreSQL is available on port 5433 because 5432 is commonly occupied by
another local instance:

```sh
psql -p 5433 -d cbc_dev
```

The canonical Ecto application is `apps/cbc_data`. Set it up with:

```sh
secretspec run -- mix ecto.setup -r CbcData.Repo
```

See `apps/cbc_data/README.md` for the schema, temporal geography, audit, and
file-storage notes.

### Application areas

- `/uploadpage` links to the data-entry forms and CSV upload
- `/uploading` provides the site inspection, survey, WH, release, and site forms
- `/surveys` and `/combined` show survey records
- `/records` shows reference collections
- `/records/sites` and `/records/locations` show site and locality records
- `/help` explains data entry, records, access, and administration
- `/help/csv` documents supported CSV upload formats
- `/admin/migration` imports the CBC workbook
