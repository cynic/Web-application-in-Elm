defmodule CbcData.Surveys.WaterLettuceSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "water_lettuce_surveys" do
    field(:percent_damaged, :decimal)
    field(:percent_cover, :decimal)
    field(:neo_present, :boolean)
    field(:notes, :string)

    belongs_to(:weed_survey, CbcData.Surveys.WeedSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(survey, attrs) do
    survey
    |> cast(attrs, [:weed_survey_id, :percent_damaged, :percent_cover, :neo_present, :notes])
    |> validate_required([:weed_survey_id])
    |> validate_percentages()
    |> unique_constraint(:weed_survey_id)
  end

  defp validate_percentages(changeset) do
    changeset
    |> validate_number(:percent_damaged, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:percent_cover, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
  end
end

defmodule CbcData.Surveys.AzollaSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "azolla_surveys" do
    field(:percent_damaged, :decimal)
    field(:percent_cover, :decimal)
    field(:steno_present, :boolean)

    belongs_to(:weed_survey, CbcData.Surveys.WeedSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(survey, attrs) do
    survey
    |> cast(attrs, [:weed_survey_id, :percent_damaged, :percent_cover, :steno_present])
    |> validate_required([:weed_survey_id])
    |> validate_number(:percent_damaged, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:percent_cover, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> unique_constraint(:weed_survey_id)
  end
end

defmodule CbcData.Surveys.SalviniaSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "salvinia_surveys" do
    field(:percent_damaged, :decimal)
    field(:percent_cover, :decimal)
    field(:cyrto_present, :boolean)
    field(:notes, :string)

    belongs_to(:weed_survey, CbcData.Surveys.WeedSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(survey, attrs) do
    survey
    |> cast(attrs, [:weed_survey_id, :percent_damaged, :percent_cover, :cyrto_present, :notes])
    |> validate_required([:weed_survey_id])
    |> validate_number(:percent_damaged, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:percent_cover, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> unique_constraint(:weed_survey_id)
  end
end

defmodule CbcData.Surveys.ParrotsFeatherSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "parrots_feather_surveys" do
    field(:percent_damaged, :decimal)
    field(:percent_cover, :decimal)
    field(:lysathia_present, :boolean)

    belongs_to(:weed_survey, CbcData.Surveys.WeedSurvey)
    has_many(:pf_quadrat_surveys, CbcData.Surveys.PfQuadratSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(survey, attrs) do
    survey
    |> cast(attrs, [:weed_survey_id, :percent_damaged, :percent_cover, :lysathia_present])
    |> validate_required([:weed_survey_id])
    |> validate_number(:percent_damaged, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> validate_number(:percent_cover, greater_than_or_equal_to: 0, less_than_or_equal_to: 100)
    |> unique_constraint(:weed_survey_id)
  end
end

defmodule CbcData.Surveys.PfQuadratSurvey do
  use Ecto.Schema
  import Ecto.Changeset

  schema "pf_quadrat_surveys" do
    field(:stems_in_quadrat, :integer)
    field(:damaged_stems, :integer)

    belongs_to(:parrots_feather_survey, CbcData.Surveys.ParrotsFeatherSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(quadrat, attrs) do
    quadrat
    |> cast(attrs, [:parrots_feather_survey_id, :stems_in_quadrat, :damaged_stems])
    |> validate_required([:parrots_feather_survey_id])
    |> validate_number(:stems_in_quadrat, greater_than_or_equal_to: 0)
    |> validate_number(:damaged_stems, greater_than_or_equal_to: 0)
    |> validate_damaged_stems()
  end

  defp validate_damaged_stems(changeset) do
    stems = get_field(changeset, :stems_in_quadrat)
    damaged = get_field(changeset, :damaged_stems)

    if is_integer(stems) and is_integer(damaged) and damaged > stems do
      add_error(changeset, :damaged_stems, "cannot exceed stems_in_quadrat")
    else
      changeset
    end
  end
end
