defmodule CbcData.Repo.Migrations.EnableExtensions do
  use Ecto.Migration

  def up do
    execute("CREATE EXTENSION IF NOT EXISTS postgis")
    execute("CREATE EXTENSION IF NOT EXISTS btree_gist")
    execute("CREATE EXTENSION IF NOT EXISTS pg_trgm")
  end

  def down do
    execute("DROP EXTENSION IF EXISTS pg_trgm")
    execute("DROP EXTENSION IF EXISTS btree_gist")
    execute("DROP EXTENSION IF EXISTS postgis")
  end
end
