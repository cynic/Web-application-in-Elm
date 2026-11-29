# CBC Data Portal

Phoenix/Elixir application that serves precompiled Elm applications, with a
PostgreSQL/Ecto data layer being introduced alongside the legacy MongoDB data
layer during the transition.

## Development environment

The environment is provided by [devenv](https://devenv.sh/) and includes:

- PostgreSQL 18 with PostGIS on port 5433
- MongoDB on port 27017 (legacy application only; to be removed)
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
devenv up
```

The `mix setup` alias will become the one-step command once the Ecto
application exists; for now the explicit commands above avoid the
not-yet-configured Ecto repo in `water_weeds`.

`devenv up` starts PostgreSQL, MongoDB, and Phoenix. The application is then
available at <http://localhost:4000>.

PostgreSQL and MongoDB must be running before `mix test`, because the legacy
application still starts its MongoDB client. Start them in the background with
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

Development and test now read through the SQL compatibility layer. To fall back
to the legacy Mongo collections for a session:

```sh
CBC_DATA_BACKEND=mongo devenv up
```
