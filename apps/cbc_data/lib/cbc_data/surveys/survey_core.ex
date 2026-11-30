defmodule CbcData.Surveys.SiteSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "site_surveys" do
    field(:surveyed_on, :date)
    field(:survey_year, :integer)
    field(:date_precision, :string, default: "exact")
    field(:survey_type, :string)
    field(:notes, :string)
    field(:weather, :string)
    field(:approved, :boolean, default: false)
    field(:approved_by, :string)
    field(:approved_at, :utc_datetime_usec)
    field(:created_by, :string)
    field(:updated_by, :string)
    field(:source, :string, default: "web")
    field(:legacy_survey_id, :string)

    belongs_to(:location, CbcData.ReferenceData.Location)
    belongs_to(:site, CbcData.ReferenceData.Site)
    belongs_to(:surveyor, CbcData.ReferenceData.Surveyor)

    has_many(:site_survey_programs, CbcData.Surveys.SiteSurveyProgram)
    has_many(:site_survey_agents, CbcData.Surveys.SiteSurveyAgent)
    has_many(:weed_surveys, CbcData.Surveys.WeedSurvey)
    has_many(:coverage_estimates, CbcData.Surveys.CoverageEstimate)
    has_many(:other_weeds_present, CbcData.Surveys.OtherWeedPresent)
    has_many(:attachments, CbcData.Files.Attachment)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(site_survey, attrs) do
    site_survey
    |> cast(attrs, [
      :location_id,
      :site_id,
      :surveyor_id,
      :surveyed_on,
      :survey_year,
      :date_precision,
      :survey_type,
      :notes,
      :weather,
      :approved,
      :approved_by,
      :approved_at,
      :created_by,
      :updated_by,
      :source,
      :legacy_survey_id
    ])
    |> validate_inclusion(:date_precision, ~w(exact month year unknown))
    |> validate_number(:survey_year, greater_than_or_equal_to: 1900)
  end
end

defmodule CbcData.Surveys.SiteSurveyProgram do
  use Ecto.Schema
  import Ecto.Changeset

  schema "site_survey_programs" do
    belongs_to(:site_survey, CbcData.Surveys.SiteSurvey)
    belongs_to(:program, CbcData.ReferenceData.Program)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(link, attrs) do
    link
    |> cast(attrs, [:site_survey_id, :program_id])
    |> validate_required([:site_survey_id, :program_id])
    |> unique_constraint([:site_survey_id, :program_id])
  end
end

defmodule CbcData.Surveys.SiteSurveyAgent do
  use Ecto.Schema
  import Ecto.Changeset

  schema "site_survey_agents" do
    field(:kind, :string, default: "control")
    field(:notes, :string)

    belongs_to(:site_survey, CbcData.Surveys.SiteSurvey)
    belongs_to(:agent, CbcData.ReferenceData.Agent)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(link, attrs) do
    link
    |> cast(attrs, [:site_survey_id, :agent_id, :kind, :notes])
    |> validate_required([:site_survey_id, :agent_id, :kind])
    |> validate_inclusion(:kind, ~w(control observed))
    |> unique_constraint([:site_survey_id, :agent_id, :kind])
  end
end

defmodule CbcData.Surveys.WeedSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  @kinds ~w(water_hyacinth water_lettuce azolla salvinia parrots_feather other)

  schema "weed_surveys" do
    field(:kind, :string)
    field(:notes, :string)

    belongs_to(:site_survey, CbcData.Surveys.SiteSurvey)
    belongs_to(:weed, CbcData.ReferenceData.Weed)

    has_one(:water_lettuce_survey, CbcData.Surveys.WaterLettuceSurvey)
    has_one(:azolla_survey, CbcData.Surveys.AzollaSurvey)
    has_one(:salvinia_survey, CbcData.Surveys.SalviniaSurvey)
    has_one(:parrots_feather_survey, CbcData.Surveys.ParrotsFeatherSurvey)
    has_one(:wh_survey, CbcData.Surveys.WhSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def kinds, do: @kinds

  def changeset(weed_survey, attrs) do
    weed_survey
    |> cast(attrs, [:site_survey_id, :weed_id, :kind, :notes])
    |> validate_required([:site_survey_id, :weed_id, :kind])
    |> validate_inclusion(:kind, @kinds)
    |> unique_constraint([:site_survey_id, :weed_id])
  end
end

defmodule CbcData.Surveys.CoverageEstimate do
  use Ecto.Schema
  import Ecto.Changeset

  schema "coverage_estimates" do
    field(:percentage_cover, :decimal)

    belongs_to(:site_survey, CbcData.Surveys.SiteSurvey)
    belongs_to(:weed, CbcData.ReferenceData.Weed)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(estimate, attrs) do
    estimate
    |> cast(attrs, [:site_survey_id, :weed_id, :percentage_cover])
    |> validate_required([:site_survey_id, :weed_id, :percentage_cover])
    |> validate_number(:percentage_cover, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> unique_constraint([:site_survey_id, :weed_id])
  end
end

defmodule CbcData.Surveys.OtherWeedPresent do
  use Ecto.Schema
  import Ecto.Changeset

  schema "other_weeds_present" do
    belongs_to(:site_survey, CbcData.Surveys.SiteSurvey)
    belongs_to(:weed, CbcData.ReferenceData.Weed)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(present, attrs) do
    present
    |> cast(attrs, [:site_survey_id, :weed_id])
    |> validate_required([:site_survey_id, :weed_id])
    |> unique_constraint([:site_survey_id, :weed_id])
  end
end

defmodule CbcData.Surveys.AgentRelease do
  use Ecto.Schema
  import Ecto.Changeset

  schema "agent_releases" do
    field(:date_released, :date)
    field(:number_released, :integer)
    field(:note, :string)

    belongs_to(:site, CbcData.ReferenceData.Site)
    belongs_to(:location, CbcData.ReferenceData.Location)
    belongs_to(:agent, CbcData.ReferenceData.Agent)
    belongs_to(:rearing_entity, CbcData.ReferenceData.RearingEntity)
    belongs_to(:implementer, CbcData.ReferenceData.Implementer)

    has_many(:attachments, CbcData.Files.Attachment)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(release, attrs) do
    release
    |> cast(attrs, [
      :site_id,
      :location_id,
      :agent_id,
      :date_released,
      :number_released,
      :note,
      :rearing_entity_id,
      :implementer_id
    ])
    |> validate_required([:agent_id])
    |> validate_number(:number_released, greater_than_or_equal_to: 0)
  end
end
