defmodule CbcData.Surveys do
  @moduledoc """
  Survey write/read entry points.

  Writes go through `Ecto.Multi` and are recorded in the audit trail.
  """

  import Ecto.Query

  alias CbcData.Audit
  alias CbcData.Repo
  alias CbcData.Surveys.CoverageEstimate
  alias CbcData.Surveys.SiteSurvey
  alias CbcData.Surveys.WeedSurvey
  alias CbcData.Surveys.WhSurvey

  def list_site_surveys do
    SiteSurvey
    |> preload([:location, :site, :surveyor, :attachments, :weed_surveys])
    |> order_by([s], desc: s.surveyed_on, desc: s.id)
    |> Repo.all()
  end

  def get_site_survey!(id) do
    SiteSurvey
    |> preload([
      :location,
      :site,
      :surveyor,
      :site_survey_programs,
      :coverage_estimates,
      :other_weeds_present,
      :attachments,
      weed_surveys: [
        :weed,
        :water_lettuce_survey,
        :azolla_survey,
        :salvinia_survey,
        :parrots_feather_survey,
        wh_survey: [
          :wh_quadrat_observations,
          :plant_observations,
          wh_agent_surveys: [
            :moth_observations,
            :weevil_observations,
            :mite_observations,
            :mirid_observations,
            :pathogen_observations
          ]
        ]
      ]
    ])
    |> Repo.get!(id)
  end

  def create_site_survey(attrs, audit \\ %{}) do
    insert_one(
      :site_survey,
      SiteSurvey.changeset(%SiteSurvey{}, attrs),
      audit,
      "site_survey"
    )
  end

  def create_weed_survey(attrs, audit \\ %{}) do
    insert_one(
      :weed_survey,
      WeedSurvey.changeset(%WeedSurvey{}, attrs),
      audit,
      "weed_survey"
    )
  end

  def create_coverage_estimate(attrs, audit \\ %{}) do
    insert_one(
      :coverage_estimate,
      CoverageEstimate.changeset(%CoverageEstimate{}, attrs),
      audit,
      "coverage_estimate"
    )
  end

  def create_wh_survey(attrs, audit \\ %{}) do
    insert_one(
      :wh_survey,
      WhSurvey.changeset(%WhSurvey{}, attrs),
      audit,
      "wh_survey"
    )
  end

  def approve_site_survey(%SiteSurvey{} = survey, approver_email, audit \\ %{}) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    attrs = %{
      approved: true,
      approved_by: approver_email,
      approved_at: now,
      updated_by: approver_email
    }

    Ecto.Multi.new()
    |> Ecto.Multi.update(:site_survey, SiteSurvey.changeset(survey, attrs))
    |> Audit.multi(
      :site_survey,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:actor_email, approver_email)
      |> Map.put(:action, "approve")
      |> Map.put(:entity_type, "site_survey")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{site_survey: updated}} -> {:ok, updated}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  defp insert_one(key, changeset, audit, entity_type) do
    Ecto.Multi.new()
    |> Ecto.Multi.insert(key, changeset)
    |> Audit.multi(
      key,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:action, "insert")
      |> Map.put(:entity_type, entity_type)
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{^key => entity}} -> {:ok, entity}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end
end
