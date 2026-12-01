defmodule CbcData.Surveys.WhSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "wh_surveys" do
    field(:site_cover, :decimal)
    field(:time_buttons_replaced, :utc_datetime_usec)
    field(:mat_sample_size, :decimal)
    field(:notes, :string)

    belongs_to(:weed_survey, CbcData.Surveys.WeedSurvey)
    has_many(:wh_quadrat_observations, CbcData.Surveys.WhQuadratObservation)
    has_many(:plant_observations, CbcData.Surveys.PlantObservation)
    has_many(:wh_agent_surveys, CbcData.Surveys.WhAgentSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(survey, attrs) do
    survey
    |> cast(attrs, [
      :weed_survey_id,
      :site_cover,
      :time_buttons_replaced,
      :mat_sample_size,
      :notes
    ])
    |> validate_required([:weed_survey_id])
    |> validate_number(:site_cover, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:mat_sample_size, greater_than_or_equal_to: 0)
    |> unique_constraint(:weed_survey_id)
  end
end

defmodule CbcData.Surveys.WhQuadratObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "wh_quadrat_observations" do
    field(:quadrat_number, :integer)
    field(:individual_plants, :integer)
    field(:above_living_biomass, :decimal)
    field(:below_living_biomass, :decimal)
    field(:dead_biomass, :decimal)

    belongs_to(:wh_survey, CbcData.Surveys.WhSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :wh_survey_id,
      :quadrat_number,
      :individual_plants,
      :above_living_biomass,
      :below_living_biomass,
      :dead_biomass
    ])
    |> validate_required([:wh_survey_id])
    |> validate_number(:quadrat_number, greater_than: 0)
    |> validate_number(:individual_plants, greater_than_or_equal_to: 0)
    |> validate_number(:above_living_biomass, greater_than_or_equal_to: 0)
    |> validate_number(:below_living_biomass, greater_than_or_equal_to: 0)
    |> validate_number(:dead_biomass, greater_than_or_equal_to: 0)
  end
end

defmodule CbcData.Surveys.PlantObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "plant_observations" do
    field(:plant_number, :integer)
    field(:longest_petiole, :decimal)
    field(:leaf2_petiole_length, :decimal)
    field(:leaf2_area, :decimal)
    field(:leaf2_scars, :integer)
    field(:leaf2_mines, :integer)
    field(:mite_leaf5_damage, :decimal)
    field(:mirid_leaf4_damage, :decimal)
    field(:damage_notes, :string)
    field(:max_root_length, :decimal)
    field(:num_ramets, :integer)
    field(:num_flowers, :integer)
    field(:num_leaves, :integer)

    belongs_to(:wh_survey, CbcData.Surveys.WhSurvey)

    belongs_to(:plant_phenostage, CbcData.ReferenceData.PlantPhenostage,
      foreign_key: :plants_phenostage_id
    )

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :wh_survey_id,
      :plant_number,
      :plants_phenostage_id,
      :longest_petiole,
      :leaf2_petiole_length,
      :leaf2_area,
      :leaf2_scars,
      :leaf2_mines,
      :mite_leaf5_damage,
      :mirid_leaf4_damage,
      :damage_notes,
      :max_root_length,
      :num_ramets,
      :num_flowers,
      :num_leaves
    ])
    |> validate_required([:wh_survey_id])
    |> validate_number(:plant_number, greater_than: 0)
    |> validate_number(:longest_petiole, greater_than_or_equal_to: 0)
    |> validate_number(:leaf2_petiole_length, greater_than_or_equal_to: 0)
    |> validate_number(:leaf2_area, greater_than_or_equal_to: 0)
    |> validate_number(:leaf2_scars, greater_than_or_equal_to: 0)
    |> validate_number(:leaf2_mines, greater_than_or_equal_to: 0)
    |> validate_number(:mite_leaf5_damage,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:mirid_leaf4_damage,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
    |> validate_number(:max_root_length, greater_than_or_equal_to: 0)
    |> validate_number(:num_ramets, greater_than_or_equal_to: 0)
    |> validate_number(:num_flowers, greater_than_or_equal_to: 0)
    |> validate_number(:num_leaves, greater_than_or_equal_to: 0)
  end
end

defmodule CbcData.Surveys.WhAgentSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "wh_agent_surveys" do
    field(:adult_mirids, :boolean)
    field(:approx_mirids, :integer)

    belongs_to(:wh_survey, CbcData.Surveys.WhSurvey)

    has_many(:moth_observations, CbcData.Surveys.MothObservation,
      foreign_key: :wh_agents_survey_id
    )

    has_many(:weevil_observations, CbcData.Surveys.WeevilObservation,
      foreign_key: :wh_agents_survey_id
    )

    has_many(:mite_observations, CbcData.Surveys.MiteObservation,
      foreign_key: :wh_agents_survey_id
    )

    has_many(:mirid_observations, CbcData.Surveys.MiridObservation,
      foreign_key: :wh_agents_survey_id
    )

    has_many(:pathogen_observations, CbcData.Surveys.PathogenObservation,
      foreign_key: :wh_agents_survey_id
    )

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(survey, attrs) do
    survey
    |> cast(attrs, [:wh_survey_id, :adult_mirids, :approx_mirids])
    |> validate_required([:wh_survey_id])
    |> validate_number(:approx_mirids, greater_than_or_equal_to: 0)
  end
end

defmodule CbcData.Surveys.MothObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "moth_observations" do
    field(:present, :boolean)
    field(:larvae, :boolean)
    field(:pupae, :boolean)
    field(:petioles_mined, :integer)
    field(:raw_notes, :string)

    belongs_to(:wh_agent_survey, CbcData.Surveys.WhAgentSurvey, foreign_key: :wh_agents_survey_id)

    belongs_to(:agent, CbcData.ReferenceData.Agent)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :wh_agents_survey_id,
      :agent_id,
      :present,
      :larvae,
      :pupae,
      :petioles_mined,
      :raw_notes
    ])
    |> validate_required([:wh_agents_survey_id, :agent_id])
    |> validate_number(:petioles_mined, greater_than_or_equal_to: 0)
  end
end

defmodule CbcData.Surveys.WeevilObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "weevil_observations" do
    field(:present, :boolean)
    field(:feeding_scars, :integer)
    field(:larvae_instar_1, :integer)
    field(:larvae_instar_2, :integer)
    field(:larvae_instar_3, :integer)
    field(:petioles_mined, :integer)
    field(:pupae, :boolean)
    field(:raw_notes, :string)

    belongs_to(:wh_agent_survey, CbcData.Surveys.WhAgentSurvey, foreign_key: :wh_agents_survey_id)

    belongs_to(:agent, CbcData.ReferenceData.Agent)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :wh_agents_survey_id,
      :agent_id,
      :present,
      :feeding_scars,
      :larvae_instar_1,
      :larvae_instar_2,
      :larvae_instar_3,
      :petioles_mined,
      :pupae,
      :raw_notes
    ])
    |> validate_required([:wh_agents_survey_id, :agent_id])
    |> validate_number(:feeding_scars, greater_than_or_equal_to: 0)
    |> validate_number(:larvae_instar_1, greater_than_or_equal_to: 0)
    |> validate_number(:larvae_instar_2, greater_than_or_equal_to: 0)
    |> validate_number(:larvae_instar_3, greater_than_or_equal_to: 0)
    |> validate_number(:petioles_mined, greater_than_or_equal_to: 0)
  end
end

defmodule CbcData.Surveys.MiteObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "mite_observations" do
    field(:damage_percentage, :decimal)
    field(:damage_notes, :string)

    belongs_to(:wh_agent_survey, CbcData.Surveys.WhAgentSurvey, foreign_key: :wh_agents_survey_id)

    belongs_to(:agent, CbcData.ReferenceData.Agent)
    belongs_to(:leaf_damage_scale, CbcData.ReferenceData.LeafDamageScale)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :wh_agents_survey_id,
      :agent_id,
      :leaf_damage_scale_id,
      :damage_percentage,
      :damage_notes
    ])
    |> validate_required([:wh_agents_survey_id, :agent_id])
    |> validate_number(:damage_percentage,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
  end
end

defmodule CbcData.Surveys.MiridObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "mirid_observations" do
    field(:nymphs, :boolean)
    field(:damage_percentage, :decimal)
    field(:damage_notes, :string)

    belongs_to(:wh_agent_survey, CbcData.Surveys.WhAgentSurvey, foreign_key: :wh_agents_survey_id)

    belongs_to(:agent, CbcData.ReferenceData.Agent)
    belongs_to(:leaf_damage_scale, CbcData.ReferenceData.LeafDamageScale)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :wh_agents_survey_id,
      :agent_id,
      :leaf_damage_scale_id,
      :nymphs,
      :damage_percentage,
      :damage_notes
    ])
    |> validate_required([:wh_agents_survey_id, :agent_id])
    |> validate_number(:damage_percentage,
      greater_than_or_equal_to: 0,
      less_than_or_equal_to: 100
    )
  end
end

defmodule CbcData.Surveys.PathogenObservation do
  use Ecto.Schema
  import Ecto.Changeset

  schema "pathogen_observations" do
    field(:present, :boolean)
    field(:pathogen_name, :string)

    belongs_to(:wh_agent_survey, CbcData.Surveys.WhAgentSurvey, foreign_key: :wh_agents_survey_id)

    belongs_to(:agent, CbcData.ReferenceData.Agent)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [:wh_agents_survey_id, :agent_id, :present, :pathogen_name])
    |> validate_required([:wh_agents_survey_id, :agent_id])
  end
end
