defmodule CbcData.SurveysTest do
  use CbcData.DataCase, async: true

  alias CbcData.Audit
  alias CbcData.Compat
  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.Surveyor
  alias CbcData.ReferenceData.Weed
  alias CbcData.Surveys

  defp survey_fixture do
    {:ok, location} = Geography.create_location(%{name: "Survey lake"})
    {:ok, site} = Geography.create_site(%{location_id: location.id, name: "Survey site"})
    {:ok, surveyor} = ReferenceData.create(Surveyor, %{name: "Surveyor"})
    {:ok, weed} = ReferenceData.create(Weed, %{common_name: "Water hyacinth"})

    {:ok, survey} =
      Surveys.create_site_survey(%{
        location_id: location.id,
        site_id: site.id,
        surveyor_id: surveyor.id,
        surveyed_on: ~D[2026-02-01],
        date_precision: "exact",
        legacy_survey_id: "fixture-1"
      })

    {survey, weed}
  end

  test "creates survey data with coverage and a water hyacinth survey" do
    {survey, weed} = survey_fixture()

    assert {:ok, weed_survey} =
             Surveys.create_weed_survey(%{
               site_survey_id: survey.id,
               weed_id: weed.id,
               kind: "water_hyacinth"
             })

    assert {:ok, estimate} =
             Surveys.create_coverage_estimate(%{
               site_survey_id: survey.id,
               weed_id: weed.id,
               percentage_cover: Decimal.new("42.5")
             })

    assert estimate.percentage_cover == Decimal.new("42.5")

    assert {:ok, wh_survey} =
             Surveys.create_wh_survey(%{
               weed_survey_id: weed_survey.id,
               site_cover: Decimal.new("80"),
               mat_sample_size: Decimal.new("12.5")
             })

    assert wh_survey.mat_sample_size == Decimal.new("12.5")

    loaded = Surveys.get_site_survey!(survey.id)
    assert [loaded_weed_survey] = loaded.weed_surveys
    assert loaded_weed_survey.wh_survey.id == wh_survey.id
  end

  test "rejects coverage outside 0..100" do
    {survey, weed} = survey_fixture()

    assert {:error, changeset} =
             Surveys.create_coverage_estimate(%{
               site_survey_id: survey.id,
               weed_id: weed.id,
               percentage_cover: Decimal.new("101")
             })

    assert changeset.errors[:percentage_cover]
  end

  test "approving a survey records an audit action" do
    {survey, _weed} = survey_fixture()

    assert {:ok, approved} = Surveys.approve_site_survey(survey, "admin@example.com")
    assert approved.approved
    assert approved.approved_by == "admin@example.com"

    assert Enum.any?(Audit.list_events(), fn event ->
             event.action == "approve" and event.entity_type == "site_survey"
           end)
  end

  test "projects a site survey into the legacy JSON shape" do
    {survey, _weed} = survey_fixture()

    summary =
      survey.id
      |> Surveys.get_site_survey!()
      |> Compat.site_survey_summary()

    assert summary["id"] == to_string(survey.id)
    assert summary["surveyId"] == "fixture-1"
    assert summary["site"] == "Survey site"
    assert summary["location"] == "Survey lake"
    assert summary["approved"] == false
  end

  test "approves a survey through the compatibility layer" do
    {survey, _weed} = survey_fixture()

    assert {:ok, approved} = Compat.approve_survey(survey.id, "admin@example.com")
    assert approved.approved
    assert approved.approved_by == "admin@example.com"
  end
end
