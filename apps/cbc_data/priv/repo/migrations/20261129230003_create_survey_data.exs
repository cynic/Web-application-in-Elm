defmodule CbcData.Repo.Migrations.CreateSurveyData do
  use Ecto.Migration

  def change do
    create table(:site_surveys) do
      add(:location_id, references(:locations, on_delete: :nilify_all))
      add(:site_id, references(:sites, on_delete: :nilify_all))
      add(:surveyor_id, references(:surveyors, on_delete: :nilify_all))
      add(:surveyed_on, :date)
      add(:survey_year, :integer)
      add(:date_precision, :string, null: false, default: "exact")
      add(:notes, :text)
      add(:weather, :text)
      add(:approved, :boolean, null: false, default: false)
      add(:approved_by, :text)
      add(:approved_at, :utc_datetime_usec)
      add(:created_by, :text)
      add(:updated_by, :text)
      add(:source, :string, null: false, default: "web")
      add(:legacy_survey_id, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:site_surveys, [:location_id]))
    create(index(:site_surveys, [:site_id]))
    create(index(:site_surveys, [:surveyor_id]))
    create(index(:site_surveys, [:surveyed_on]))
    create(index(:site_surveys, [:legacy_survey_id]))
    create(index(:site_surveys, [:approved]))

    create(
      constraint(:site_surveys, :site_surveys_date_precision_valid,
        check: "date_precision IN ('exact', 'month', 'year', 'unknown')"
      )
    )

    create table(:site_survey_programs) do
      add(:site_survey_id, references(:site_surveys, on_delete: :delete_all), null: false)
      add(:program_id, references(:programs, on_delete: :delete_all), null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:site_survey_programs, [:site_survey_id, :program_id]))
    create(index(:site_survey_programs, [:program_id]))

    create table(:weed_surveys) do
      add(:site_survey_id, references(:site_surveys, on_delete: :delete_all), null: false)
      add(:weed_id, references(:weeds, on_delete: :restrict), null: false)
      add(:kind, :string, null: false)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:weed_surveys, [:site_survey_id, :weed_id]))
    create(index(:weed_surveys, [:weed_id]))

    create(
      constraint(:weed_surveys, :weed_surveys_kind_valid,
        check:
          "kind IN ('water_hyacinth', 'water_lettuce', 'azolla', 'salvinia', 'parrots_feather', 'other')"
      )
    )

    create table(:coverage_estimates) do
      add(:site_survey_id, references(:site_surveys, on_delete: :delete_all), null: false)
      add(:weed_id, references(:weeds, on_delete: :restrict), null: false)
      add(:percentage_cover, :decimal, precision: 5, scale: 2, null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:coverage_estimates, [:site_survey_id, :weed_id]))
    create(index(:coverage_estimates, [:weed_id]))

    create(
      constraint(:coverage_estimates, :coverage_estimates_percentage_range,
        check: "percentage_cover >= 0 AND percentage_cover <= 100"
      )
    )

    create table(:other_weeds_present) do
      add(:site_survey_id, references(:site_surveys, on_delete: :delete_all), null: false)
      add(:weed_id, references(:weeds, on_delete: :restrict), null: false)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:other_weeds_present, [:site_survey_id, :weed_id]))
    create(index(:other_weeds_present, [:weed_id]))

    create_weed_survey_subtables()
  end

  defp create_weed_survey_subtables do
    create table(:water_lettuce_surveys) do
      add(:weed_survey_id, references(:weed_surveys, on_delete: :delete_all), null: false)
      add(:percent_damaged, :decimal, precision: 5, scale: 2)
      add(:percent_cover, :decimal, precision: 5, scale: 2)
      add(:neo_present, :boolean)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:water_lettuce_surveys, [:weed_survey_id]))

    create(
      constraint(:water_lettuce_surveys, :water_lettuce_surveys_percent_ranges,
        check:
          "(percent_damaged IS NULL OR (percent_damaged >= 0 AND percent_damaged <= 100)) AND " <>
            "(percent_cover IS NULL OR (percent_cover >= 0 AND percent_cover <= 100))"
      )
    )

    create table(:azolla_surveys) do
      add(:weed_survey_id, references(:weed_surveys, on_delete: :delete_all), null: false)
      add(:percent_damaged, :decimal, precision: 5, scale: 2)
      add(:percent_cover, :decimal, precision: 5, scale: 2)
      add(:steno_present, :boolean)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:azolla_surveys, [:weed_survey_id]))

    create(
      constraint(:azolla_surveys, :azolla_surveys_percent_ranges,
        check:
          "(percent_damaged IS NULL OR (percent_damaged >= 0 AND percent_damaged <= 100)) AND " <>
            "(percent_cover IS NULL OR (percent_cover >= 0 AND percent_cover <= 100))"
      )
    )

    create table(:salvinia_surveys) do
      add(:weed_survey_id, references(:weed_surveys, on_delete: :delete_all), null: false)
      add(:percent_damaged, :decimal, precision: 5, scale: 2)
      add(:percent_cover, :decimal, precision: 5, scale: 2)
      add(:cyrto_present, :boolean)
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:salvinia_surveys, [:weed_survey_id]))

    create(
      constraint(:salvinia_surveys, :salvinia_surveys_percent_ranges,
        check:
          "(percent_damaged IS NULL OR (percent_damaged >= 0 AND percent_damaged <= 100)) AND " <>
            "(percent_cover IS NULL OR (percent_cover >= 0 AND percent_cover <= 100))"
      )
    )

    create table(:parrots_feather_surveys) do
      add(:weed_survey_id, references(:weed_surveys, on_delete: :delete_all), null: false)
      add(:percent_damaged, :decimal, precision: 5, scale: 2)
      add(:percent_cover, :decimal, precision: 5, scale: 2)
      add(:lysathia_present, :boolean)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:parrots_feather_surveys, [:weed_survey_id]))

    create(
      constraint(:parrots_feather_surveys, :parrots_feather_surveys_percent_ranges,
        check:
          "(percent_damaged IS NULL OR (percent_damaged >= 0 AND percent_damaged <= 100)) AND " <>
            "(percent_cover IS NULL OR (percent_cover >= 0 AND percent_cover <= 100))"
      )
    )

    create table(:pf_quadrat_surveys) do
      add(
        :parrots_feather_survey_id,
        references(:parrots_feather_surveys, on_delete: :delete_all),
        null: false
      )

      add(:stems_in_quadrat, :integer)
      add(:damaged_stems, :integer)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:pf_quadrat_surveys, [:parrots_feather_survey_id]))

    create(
      constraint(:pf_quadrat_surveys, :pf_quadrat_surveys_counts_nonnegative,
        check:
          "(stems_in_quadrat IS NULL OR stems_in_quadrat >= 0) AND " <>
            "(damaged_stems IS NULL OR damaged_stems >= 0)"
      )
    )

    create table(:wh_surveys) do
      add(:weed_survey_id, references(:weed_surveys, on_delete: :delete_all), null: false)
      add(:site_cover, :decimal, precision: 5, scale: 2)
      add(:time_buttons_replaced, :utc_datetime_usec)
      add(:mat_sample_size, :decimal, precision: 10, scale: 2)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:wh_surveys, [:weed_survey_id]))

    create(
      constraint(:wh_surveys, :wh_surveys_values_nonnegative,
        check:
          "(site_cover IS NULL OR (site_cover >= 0 AND site_cover <= 100)) AND " <>
            "(mat_sample_size IS NULL OR mat_sample_size >= 0)"
      )
    )

    create table(:wh_quadrat_observations) do
      add(:wh_survey_id, references(:wh_surveys, on_delete: :delete_all), null: false)
      add(:individual_plants, :integer)
      add(:above_living_biomass, :decimal, precision: 10, scale: 3)
      add(:below_living_biomass, :decimal, precision: 10, scale: 3)
      add(:dead_biomass, :decimal, precision: 10, scale: 3)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:wh_quadrat_observations, [:wh_survey_id]))

    create(
      constraint(:wh_quadrat_observations, :wh_quadrat_observations_nonnegative,
        check:
          "(individual_plants IS NULL OR individual_plants >= 0) AND " <>
            "(above_living_biomass IS NULL OR above_living_biomass >= 0) AND " <>
            "(below_living_biomass IS NULL OR below_living_biomass >= 0) AND " <>
            "(dead_biomass IS NULL OR dead_biomass >= 0)"
      )
    )

    create table(:plant_observations) do
      add(:wh_survey_id, references(:wh_surveys, on_delete: :delete_all), null: false)

      add(
        :plants_phenostage_id,
        references(:plant_phenostages, on_delete: :nilify_all)
      )

      add(:longest_petiole, :decimal, precision: 10, scale: 2)
      add(:leaf2_petiole_length, :decimal, precision: 10, scale: 2)
      add(:leaf2_area, :decimal, precision: 10, scale: 2)
      add(:max_root_length, :decimal, precision: 10, scale: 2)
      add(:num_ramets, :integer)
      add(:num_flowers, :integer)
      add(:num_leaves, :integer)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:plant_observations, [:wh_survey_id]))
    create(index(:plant_observations, [:plants_phenostage_id]))

    create(
      constraint(:plant_observations, :plant_observations_nonnegative,
        check:
          "(longest_petiole IS NULL OR longest_petiole >= 0) AND " <>
            "(leaf2_petiole_length IS NULL OR leaf2_petiole_length >= 0) AND " <>
            "(leaf2_area IS NULL OR leaf2_area >= 0) AND " <>
            "(max_root_length IS NULL OR max_root_length >= 0) AND " <>
            "(num_ramets IS NULL OR num_ramets >= 0) AND " <>
            "(num_flowers IS NULL OR num_flowers >= 0) AND " <>
            "(num_leaves IS NULL OR num_leaves >= 0)"
      )
    )

    create table(:wh_agent_surveys) do
      add(:wh_survey_id, references(:wh_surveys, on_delete: :delete_all), null: false)
      add(:adult_mirids, :boolean)
      add(:approx_mirids, :integer)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:wh_agent_surveys, [:wh_survey_id]))

    create(
      constraint(:wh_agent_surveys, :wh_agent_surveys_approx_mirids_nonnegative,
        check: "approx_mirids IS NULL OR approx_mirids >= 0"
      )
    )

    create table(:moth_observations) do
      add(
        :wh_agents_survey_id,
        references(:wh_agent_surveys, on_delete: :delete_all),
        null: false
      )

      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:larvae, :boolean)
      add(:pupae, :boolean)
      add(:petioles_mined, :integer)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:moth_observations, [:wh_agents_survey_id]))
    create(index(:moth_observations, [:agent_id]))

    create table(:weevil_observations) do
      add(
        :wh_agents_survey_id,
        references(:wh_agent_surveys, on_delete: :delete_all),
        null: false
      )

      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:feeding_scars, :integer)
      add(:larvae_instar_1, :integer)
      add(:larvae_instar_2, :integer)
      add(:larvae_instar_3, :integer)
      add(:petioles_mined, :integer)
      add(:pupae, :boolean)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:weevil_observations, [:wh_agents_survey_id]))
    create(index(:weevil_observations, [:agent_id]))

    create(
      constraint(:weevil_observations, :weevil_observations_counts_nonnegative,
        check:
          "(feeding_scars IS NULL OR feeding_scars >= 0) AND " <>
            "(larvae_instar_1 IS NULL OR larvae_instar_1 >= 0) AND " <>
            "(larvae_instar_2 IS NULL OR larvae_instar_2 >= 0) AND " <>
            "(larvae_instar_3 IS NULL OR larvae_instar_3 >= 0) AND " <>
            "(petioles_mined IS NULL OR petioles_mined >= 0)"
      )
    )

    create table(:mite_observations) do
      add(
        :wh_agents_survey_id,
        references(:wh_agent_surveys, on_delete: :delete_all),
        null: false
      )

      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:leaf_damage_scale_id, references(:leaf_damage_scales, on_delete: :nilify_all))
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:mite_observations, [:wh_agents_survey_id]))
    create(index(:mite_observations, [:agent_id]))

    create table(:mirid_observations) do
      add(
        :wh_agents_survey_id,
        references(:wh_agent_surveys, on_delete: :delete_all),
        null: false
      )

      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:leaf_damage_scale_id, references(:leaf_damage_scales, on_delete: :nilify_all))
      add(:nymphs, :boolean)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:mirid_observations, [:wh_agents_survey_id]))
    create(index(:mirid_observations, [:agent_id]))

    create table(:pathogen_observations) do
      add(
        :wh_agents_survey_id,
        references(:wh_agent_surveys, on_delete: :delete_all),
        null: false
      )

      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:present, :boolean)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:pathogen_observations, [:wh_agents_survey_id]))
    create(index(:pathogen_observations, [:agent_id]))

    create table(:agent_releases) do
      add(:site_id, references(:sites, on_delete: :nilify_all))
      add(:location_id, references(:locations, on_delete: :nilify_all))
      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:date_released, :date)
      add(:number_released, :integer)
      add(:note, :text)
      add(:rearing_entity_id, references(:rearing_entities, on_delete: :nilify_all))
      add(:implementer_id, references(:implementers, on_delete: :nilify_all))
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:agent_releases, [:site_id]))
    create(index(:agent_releases, [:location_id]))
    create(index(:agent_releases, [:agent_id]))
    create(index(:agent_releases, [:date_released]))

    create(
      constraint(:agent_releases, :agent_releases_number_released_nonnegative,
        check: "number_released IS NULL OR number_released >= 0"
      )
    )
  end
end
