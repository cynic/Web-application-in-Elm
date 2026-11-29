defmodule CbcData.Repo.Migrations.CreateReferenceData do
  use Ecto.Migration

  def change do
    create table(:locations) do
      add(:name, :text, null: false)
      add(:nickname, :text)
      add(:legacy_location_id, :text)
      add(:coordinates, :geometry)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    execute(
      """
      ALTER TABLE locations
      ALTER COLUMN coordinates TYPE geometry(Point, 4326)
      USING coordinates::geometry(Point, 4326)
      """,
      "SELECT 1"
    )

    execute(
      "CREATE INDEX locations_coordinates_gix ON locations USING GIST (coordinates)",
      "SELECT 1"
    )

    create(
      unique_index(:locations, [:legacy_location_id], where: "legacy_location_id IS NOT NULL")
    )

    create table(:sites) do
      add(:location_id, references(:locations, on_delete: :nilify_all))
      add(:name, :text, null: false)
      add(:legacy_site_id, :text)
      add(:resolution_status, :string, null: false, default: "pending")
      add(:legacy_latitude, :float)
      add(:legacy_longitude, :float)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:sites, [:location_id]))
    create(index(:sites, [:legacy_site_id]))

    create(
      constraint(:sites, :sites_resolution_status_valid,
        check: "resolution_status IN ('verified', 'pending', 'conflict')"
      )
    )

    create table(:legacy_site_refs) do
      add(:legacy_site_id, :text, null: false)
      add(:site_id, references(:sites, on_delete: :delete_all), null: false)
      add(:source, :text)
      add(:status, :string, null: false, default: "pending")
      add(:confidence, :float)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:legacy_site_refs, [:legacy_site_id]))
    create(index(:legacy_site_refs, [:site_id]))
    create(unique_index(:legacy_site_refs, [:legacy_site_id, :site_id, :source]))

    create(
      constraint(:legacy_site_refs, :legacy_site_refs_status_valid,
        check: "status IN ('verified', 'pending', 'conflict')"
      )
    )

    create table(:surveyors) do
      add(:name, :text, null: false)
      add(:email, :text)
      add(:title, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:surveyors, [:email]))

    create table(:implementers) do
      add(:first_name, :text)
      add(:last_name, :text)
      add(:organisation, :text)
      add(:office_phone, :text)
      add(:email, :text)
      add(:address, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create table(:rearing_entities) do
      add(:entity_name, :text, null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create table(:programs) do
      add(:kind, :string, null: false)
      add(:code, :text)
      add(:name, :text, null: false)
      add(:description, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:programs, [:kind, :code], where: "code IS NOT NULL"))
    create(constraint(:programs, :programs_kind_valid, check: "kind IN ('program', 'bar')"))

    create table(:weeds) do
      add(:common_name, :text)
      add(:scientific_name, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:weeds, [:scientific_name]))

    create table(:agents) do
      add(:common_name, :text)
      add(:scientific_name, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:agents, [:scientific_name]))

    create table(:plant_phenostages) do
      add(:code, :string, null: false)
      add(:classification, :text)
      add(:description, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:plant_phenostages, [:code]))

    create table(:leaf_damage_scales) do
      add(:code, :string, null: false)
      add(:description, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:leaf_damage_scales, [:code]))

    create table(:site_contacts) do
      add(:site_id, references(:sites, on_delete: :delete_all))
      add(:first_name, :text)
      add(:last_name, :text)
      add(:organisation, :text)
      add(:office_phone, :text)
      add(:email, :text)
      add(:address, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:site_contacts, [:site_id]))
  end
end
