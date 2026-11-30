defmodule CbcData.Repo.Migrations.ExpandSchemaForWorkbook do
  use Ecto.Migration

  def change do
    expand_sites_and_locations()
    expand_survey_fields()
    expand_water_hyacinth_fields()
    expand_releases_and_attachments()
    create_site_inspections()
    create_protocols_and_aliases()
    create_weed_survey_agents()
  end

  defp expand_sites_and_locations do
    alter table(:sites) do
      add(:coordinates, :geometry)
      add(:water_body, :text)
      add(:river_system, :text)
      add(:legacy_province, :text)
      add(:contact_text, :text)
      add(:comments, :text)
      add(:legacy_metadata, :map, default: %{})
    end

    execute(
      """
      ALTER TABLE sites
      ALTER COLUMN coordinates TYPE geometry(Point, 4326)
      USING coordinates::geometry(Point, 4326)
      """,
      "SELECT 1"
    )

    execute("CREATE INDEX sites_coordinates_gix ON sites USING GIST (coordinates)", "SELECT 1")

    alter table(:locations) do
      add(:latitude_width, :float)
      add(:longitude_width, :float)
      add(:altitude, :float)
      add(:amplitude, :float)
      add(:map_name, :text)
      add(:map_zoom, :integer)
      add(:qdgc, :text)
      add(:legacy_metadata, :map, default: %{})
    end
  end

  defp expand_survey_fields do
    alter table(:site_surveys) do
      add(:data_capturer, :text)
      add(:legacy_site_id, :text)
    end

    create(index(:site_surveys, [:legacy_site_id]))

    alter table(:coverage_estimates) do
      add(:raw_value, :text)
    end

    alter table(:coverage_estimates) do
      modify(:percentage_cover, :decimal, precision: 5, scale: 2, null: true)
    end

    create(
      constraint(:coverage_estimates, :coverage_estimates_value_present,
        check: "percentage_cover IS NOT NULL OR raw_value IS NOT NULL"
      )
    )
  end

  defp expand_water_hyacinth_fields do
    alter table(:plant_observations) do
      add(:leaf2_scars, :integer)
      add(:leaf2_mines, :integer)
      add(:mite_leaf5_damage, :decimal, precision: 5, scale: 2)
      add(:mirid_leaf4_damage, :decimal, precision: 5, scale: 2)
      add(:damage_notes, :text)
    end

    create(
      constraint(:plant_observations, :plant_observations_extra_nonnegative,
        check:
          "(leaf2_scars IS NULL OR leaf2_scars >= 0) AND " <>
            "(leaf2_mines IS NULL OR leaf2_mines >= 0) AND " <>
            "(mite_leaf5_damage IS NULL OR (mite_leaf5_damage >= 0 AND mite_leaf5_damage <= 100)) AND " <>
            "(mirid_leaf4_damage IS NULL OR (mirid_leaf4_damage >= 0 AND mirid_leaf4_damage <= 100))"
      )
    )

    alter table(:wh_surveys) do
      add(:notes, :text)
    end

    alter table(:wh_quadrat_observations) do
      add(:quadrat_number, :integer)
    end

    create(
      constraint(:wh_quadrat_observations, :wh_quadrat_observations_quadrat_number,
        check: "quadrat_number IS NULL OR quadrat_number > 0"
      )
    )

    alter table(:weevil_observations) do
      add(:present, :boolean)
      add(:raw_notes, :text)
    end

    alter table(:moth_observations) do
      add(:present, :boolean)
      add(:raw_notes, :text)
    end

    alter table(:mite_observations) do
      add(:damage_percentage, :decimal, precision: 5, scale: 2)
      add(:damage_notes, :text)
    end

    create(
      constraint(:mite_observations, :mite_observations_damage_range,
        check:
          "damage_percentage IS NULL OR (damage_percentage >= 0 AND damage_percentage <= 100)"
      )
    )

    alter table(:mirid_observations) do
      add(:damage_percentage, :decimal, precision: 5, scale: 2)
      add(:damage_notes, :text)
    end

    create(
      constraint(:mirid_observations, :mirid_observations_damage_range,
        check:
          "damage_percentage IS NULL OR (damage_percentage >= 0 AND damage_percentage <= 100)"
      )
    )

    alter table(:pathogen_observations) do
      add(:pathogen_name, :text)
    end
  end

  defp expand_releases_and_attachments do
    alter table(:agent_releases) do
      add(:release_year, :integer)
      add(:contact_name, :text)
      add(:legacy_agent_text, :text)
    end

    create(
      constraint(:agent_releases, :agent_releases_year_valid,
        check: "release_year IS NULL OR (release_year >= 1900 AND release_year <= 2200)"
      )
    )

    alter table(:stored_files) do
      add(:caption, :text)
      add(:source_path, :text)
    end

    alter table(:attachments) do
      add(:legacy_image_number, :integer)
    end

    create(
      constraint(:attachments, :attachments_legacy_image_number_nonnegative,
        check: "legacy_image_number IS NULL OR legacy_image_number >= 0"
      )
    )
  end

  defp create_site_inspections do
    create table(:site_inspections) do
      add(:site_id, references(:sites, on_delete: :nilify_all))
      add(:legacy_site_id, :text)
      add(:legacy_inspection_id, :text)
      add(:inspected_on, :date)
      add(:comments, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:site_inspections, [:site_id]))
    create(index(:site_inspections, [:inspected_on]))

    create(
      unique_index(:site_inspections, [:legacy_inspection_id],
        where: "legacy_inspection_id IS NOT NULL"
      )
    )

    create table(:site_inspection_weeds) do
      add(
        :site_inspection_id,
        references(:site_inspections, on_delete: :delete_all),
        null: false
      )

      add(:weed_id, references(:weeds, on_delete: :restrict), null: false)
      add(:status, :string, null: false, default: "not_recorded")
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:site_inspection_weeds, [:site_inspection_id, :weed_id]))
    create(index(:site_inspection_weeds, [:weed_id]))

    create(
      constraint(:site_inspection_weeds, :site_inspection_weeds_status_valid,
        check: "status IN ('present', 'absent', 'not_recorded')"
      )
    )
  end

  defp create_protocols_and_aliases do
    create table(:survey_protocols) do
      add(:code, :string, null: false)
      add(:name, :text, null: false)
      add(:form_key, :string, null: false)
      add(:kind, :string, null: false)
      add(:description, :text)
      add(:active, :boolean, null: false, default: true)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:survey_protocols, [:code]))

    create(
      constraint(:survey_protocols, :survey_protocols_kind_valid,
        check: "kind IN ('weed', 'agent')"
      )
    )

    alter table(:weeds) do
      add(:survey_protocol_id, references(:survey_protocols, on_delete: :nilify_all))
    end

    alter table(:agents) do
      add(:observation_protocol_id, references(:survey_protocols, on_delete: :nilify_all))
    end

    create(index(:weeds, [:survey_protocol_id]))
    create(index(:agents, [:observation_protocol_id]))

    create table(:weed_aliases) do
      add(:weed_id, references(:weeds, on_delete: :delete_all), null: false)
      add(:alias, :text, null: false)
      add(:alias_type, :string, null: false)
      add(:source, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:weed_aliases, [:weed_id, :alias, :alias_type]))

    create(
      constraint(:weed_aliases, :weed_aliases_type_valid,
        check: "alias_type IN ('common', 'scientific', 'legacy')"
      )
    )

    create table(:agent_aliases) do
      add(:agent_id, references(:agents, on_delete: :delete_all), null: false)
      add(:alias, :text, null: false)
      add(:alias_type, :string, null: false)
      add(:source, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:agent_aliases, [:agent_id, :alias, :alias_type]))

    create(
      constraint(:agent_aliases, :agent_aliases_type_valid,
        check: "alias_type IN ('common', 'scientific', 'legacy')"
      )
    )
  end

  defp create_weed_survey_agents do
    create table(:weed_survey_agents) do
      add(
        :weed_survey_id,
        references(:weed_surveys, on_delete: :delete_all),
        null: false
      )

      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:weed_survey_agents, [:weed_survey_id, :agent_id]))
    create(index(:weed_survey_agents, [:agent_id]))
  end
end
