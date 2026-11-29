defmodule CbcData.Repo.Migrations.CreateTemporalGeography do
  use Ecto.Migration

  def change do
    create table(:administrative_units) do
      add(:level, :string, null: false)
      add(:code, :text)
      add(:current_name, :text, null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:administrative_units, [:level, :code], where: "code IS NOT NULL"))

    create(
      constraint(:administrative_units, :administrative_units_level_valid,
        check: "level IN ('continent', 'country', 'region', 'district', 'municipality')"
      )
    )

    create table(:administrative_unit_versions) do
      add(:unit_id, references(:administrative_units, on_delete: :delete_all), null: false)
      add(:name, :text, null: false)
      add(:valid_from, :date, null: false)
      add(:valid_to, :date)
      add(:boundary, :geometry)

      add(
        :parent_unit_version_id,
        references(:administrative_unit_versions, on_delete: :nilify_all)
      )

      add(:source, :text)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    execute(
      """
      ALTER TABLE administrative_unit_versions
      ALTER COLUMN boundary TYPE geometry(MultiPolygon, 4326)
      USING boundary::geometry(MultiPolygon, 4326)
      """,
      "SELECT 1"
    )

    execute(
      "CREATE INDEX administrative_unit_versions_boundary_gix ON administrative_unit_versions USING GIST (boundary)",
      "SELECT 1"
    )

    create(index(:administrative_unit_versions, [:unit_id]))
    create(index(:administrative_unit_versions, [:parent_unit_version_id]))
    create(index(:administrative_unit_versions, [:valid_from, :valid_to]))

    create(
      constraint(:administrative_unit_versions, :administrative_unit_versions_dates_valid,
        check: "valid_to IS NULL OR valid_to > valid_from"
      )
    )

    create table(:location_hierarchy_assignments) do
      add(:location_id, references(:locations, on_delete: :delete_all), null: false)
      add(:level, :string, null: false)

      add(
        :administrative_unit_version_id,
        references(:administrative_unit_versions, on_delete: :restrict),
        null: false
      )

      add(:valid_from, :date, null: false)
      add(:valid_to, :date)
      add(:method, :string, null: false, default: "manual")
      add(:confidence, :float)
      add(:source, :text)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:location_hierarchy_assignments, [:location_id]))
    create(index(:location_hierarchy_assignments, [:administrative_unit_version_id]))
    create(index(:location_hierarchy_assignments, [:level]))

    create(
      constraint(:location_hierarchy_assignments, :location_hierarchy_assignments_level_valid,
        check: "level IN ('continent', 'country', 'region', 'district', 'municipality')"
      )
    )

    create(
      constraint(:location_hierarchy_assignments, :location_hierarchy_assignments_dates_valid,
        check: "valid_to IS NULL OR valid_to > valid_from"
      )
    )

    create(
      constraint(:location_hierarchy_assignments, :location_hierarchy_assignments_method_valid,
        check: "method IN ('legacy', 'manual', 'spatial')"
      )
    )

    create(
      constraint(
        :location_hierarchy_assignments,
        :location_hierarchy_assignments_confidence_range,
        check: "confidence IS NULL OR (confidence >= 0 AND confidence <= 1)"
      )
    )

    execute(
      """
      ALTER TABLE location_hierarchy_assignments
      ADD CONSTRAINT location_hierarchy_assignments_no_overlap
      EXCLUDE USING gist (
        location_id WITH =,
        level WITH =,
        daterange(valid_from, valid_to, '[)') WITH &&
      )
      """,
      "ALTER TABLE location_hierarchy_assignments DROP CONSTRAINT location_hierarchy_assignments_no_overlap"
    )
  end
end
