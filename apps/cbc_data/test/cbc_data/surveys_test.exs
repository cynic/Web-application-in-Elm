defmodule CbcData.SurveysTest do
  use CbcData.DataCase, async: true

  alias CbcData.Audit
  alias CbcData.Compat
  alias CbcData.Files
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

  test "creates a normalized survey from legacy upload parameters" do
    {:ok, file} = Files.store("legacy photo", "legacy.jpg", kind: "photo")

    params = %{
      "surveyType" => "Post-release evaluation",
      "geospatialCoordinates" => %{
        "type" => "Point",
        "coordinates" => [30.25, -29.25]
      },
      "province" => "KwaZulu-Natal",
      "country" => "South Africa",
      "weed" => "Water hyacinth",
      "controlAgent" => "Neochetina bruchi",
      "site" => "Legacy upload site",
      "date" => "11/30/2026",
      "notes" => "Created from the upload form",
      "weeds" => Jason.encode!([%{"name" => "Azolla", "present" => true}]),
      "otherWeeds" => Jason.encode!([%{"name" => "Parrot's feather", "present" => true}]),
      "created_by" => "uploader@example.com"
    }

    assert {:ok, survey} =
             Surveys.create_from_legacy_params(
               params,
               [%{file: file, kind: "photo"}],
               %{source: "web", actor_email: "uploader@example.com"}
             )

    loaded = Surveys.get_site_survey!(survey.id)

    assert loaded.survey_type == "Post-release evaluation"
    assert loaded.surveyed_on == ~D[2026-11-30]
    assert loaded.site.name == "Legacy upload site"
    assert loaded.location.coordinates.coordinates == {30.25, -29.25}
    assert length(loaded.weed_surveys) == 2
    assert length(loaded.other_weeds_present) == 1
    assert length(loaded.site_survey_agents) == 1
    assert length(loaded.attachments) == 1
    assert hd(loaded.site_survey_agents).agent.common_name == "Neochetina bruchi"
    assert Files.read(file) == {:ok, "legacy photo"}
    assert Enum.any?(Audit.list_events(), &(&1.entity_type == "site_survey"))

    on_exit(fn -> File.rm(Files.LocalDisk.path(file.storage_key)) end)
  end

  test "rejects invalid legacy upload dates" do
    params = %{
      "geospatialCoordinates" => %{"type" => "Point", "coordinates" => [30.0, -29.0]},
      "site" => "Invalid date site",
      "date" => "not-a-date"
    }

    assert {:error, :invalid_date} = Surveys.create_from_legacy_params(params)
  end
end
