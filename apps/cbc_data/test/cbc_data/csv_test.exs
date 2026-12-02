defmodule CbcData.CSVTest do
  use CbcData.DataCase, async: true

  alias CbcData.Audit
  alias CbcData.CSV
  alias CbcData.ReferenceData.{Agent, Implementer, Location, Site, Weed}
  alias CbcData.Repo
  alias CbcData.Surveys

  alias CbcData.Surveys.{
    SiteInspection,
    SiteInspectionWeed,
    SiteSurvey,
    SiteSurveyAgent,
    WeedSurveyAgent
  }

  test "imports reference data idempotently" do
    rows = [
      %{"weedId" => "1", "weedname" => "Azolla"},
      %{"controlAgentId" => "1", "controlAgent" => "Stenopelmus"},
      %{"implementerId" => "43", "firstName" => "Alf", "surname" => "Sephton"}
    ]

    assert {:ok, first} =
             CSV.import("WeedNames", [Enum.at(rows, 0)], %{
               source: "import",
               actor_email: "csv@example.com"
             })

    assert first == %{inserted: 1, updated: 0, unchanged: 0}

    assert {:ok, second} =
             CSV.import("WeedNames", [Enum.at(rows, 0)], %{
               source: "import",
               actor_email: "csv@example.com"
             })

    assert second == %{inserted: 0, updated: 0, unchanged: 1}
    assert Repo.aggregate(Weed, :count) == 1
    assert Repo.get_by!(Weed, legacy_weed_id: 1).common_name == "Azolla"

    assert {:ok, _} = CSV.import("ControlAgents", [Enum.at(rows, 1)])
    assert Repo.get_by!(Agent, legacy_control_agent_id: 1).code == "1"

    assert {:ok, _} = CSV.import("Implementers", [Enum.at(rows, 2)])
    assert Repo.get_by!(Implementer, legacy_implementer_id: 43).first_name == "Alf"

    assert Enum.any?(Audit.list_events(), fn event ->
             event.source == "import" and event.entity_type == "weed"
           end)
  end

  test "imports sites, surveys, agents, and inspections as a chain" do
    rows = [
      {"Locations", [%{"locationId" => "L1", "location" => "CSV lake"}]},
      {"Sites",
       [
         %{
           "siteId" => "S1",
           "siteName" => "CSV site",
           "locationId" => "L1",
           "latitude" => "-29.5",
           "longitude" => "30.5"
         }
       ]},
      {"WeedNames", [%{"weedId" => "1", "weedname" => "Azolla"}]},
      {"ControlAgents", [%{"controlAgentId" => "1", "controlAgent" => "Stenopelmus"}]},
      {"Surveys",
       [
         %{
           "surveyId" => "SV1",
           "siteId" => "S1",
           "year" => "2026",
           "surveyType" => "General survey",
           "remarks" => "CSV survey"
         }
       ]},
      {"SurveyWeedAgent",
       [
         %{
           "swaid" => "1",
           "surveyId" => "SV1",
           "weedId" => "1",
           "controlAgentId" => "1"
         }
       ]},
      {"SurveyControlAgents", [%{"id" => "1", "surveyId" => "SV1", "controlAgentId" => "1"}]},
      {"SiteInspections",
       [
         %{
           "siteInspectionId" => "1",
           "siteId" => "S1",
           "inspectionDate" => "2026-12-01"
         }
       ]},
      {"SiteInspectionWeeds",
       [
         %{
           "siteInspectionWeedId" => "1",
           "siteInspectionId" => "1",
           "weedId" => "1",
           "status" => "true"
         }
       ]}
    ]

    Enum.each(rows, fn {collection, documents} ->
      assert {:ok, _counts} = CSV.import(collection, documents)
    end)

    location = Repo.get_by!(Location, legacy_location_id: "L1")
    site = Repo.get_by!(Site, legacy_site_id: "S1")
    assert site.location_id == location.id
    assert site.coordinates.coordinates == {30.5, -29.5}

    survey = Repo.get_by!(SiteSurvey, legacy_survey_id: "SV1")
    assert survey.site_id == site.id
    assert survey.survey_year == 2026
    assert survey.date_precision == "year"

    weed = Repo.get_by!(Weed, legacy_weed_id: 1)
    agent = Repo.get_by!(Agent, legacy_control_agent_id: 1)

    weed_survey =
      Surveys.get_site_survey!(survey.id).weed_surveys
      |> List.first()

    assert weed_survey.weed_id == weed.id
    assert Repo.get_by!(WeedSurveyAgent, legacy_swaid: 1).agent_id == agent.id
    assert Repo.get_by!(SiteSurveyAgent, legacy_link_id: 1).agent_id == agent.id

    inspection = Repo.get_by!(SiteInspection, legacy_inspection_id: "1")
    observation = Repo.get_by!(SiteInspectionWeed, legacy_inspection_weed_id: 1)
    assert observation.site_inspection_id == inspection.id
    assert observation.status == "present"

    # Rerunning the whole chain does not duplicate records.
    Enum.each(rows, fn {collection, documents} ->
      assert {:ok, _counts} = CSV.import(collection, documents)
    end)

    assert Repo.aggregate(SiteSurvey, :count) == 1
    assert Repo.aggregate(WeedSurveyAgent, :count) == 1
    assert Repo.aggregate(SiteInspection, :count) == 1
  end

  test "rejects unsupported collections and invalid identities" do
    assert {:error, {:unsupported_collection, "Projects"}} =
             CSV.import("Projects", [])

    assert {:error, {:row_error, 2, :missing_identifier}} =
             CSV.import("WeedNames", [%{"weedname" => "No id"}])
  end
end
