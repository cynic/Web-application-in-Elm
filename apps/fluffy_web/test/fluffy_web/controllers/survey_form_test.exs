defmodule FluffyWeb.SurveyFormTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.{Agent, Weed}
  alias CbcData.Audit
  alias CbcData.Repo
  alias CbcData.Surveys
  alias CbcData.Surveys.{CoverageEstimate, SiteInspectionWeed, SiteSurvey, WeedSurveyAgent}
  alias FluffyWeb.PageController

  setup do
    {:ok, location} = Geography.create_location(%{name: "Form lake"})
    {:ok, site} = Geography.create_site(%{location_id: location.id, name: "Form site"})

    {:ok, hyacinth} = ReferenceData.create(Weed, %{common_name: "Water hyacinth"})
    {:ok, azolla} = ReferenceData.create(Weed, %{common_name: "Azolla"})
    {:ok, salvinia} = ReferenceData.create(Weed, %{common_name: "Salvinia molesta"})
    {:ok, parrot} = ReferenceData.create(Weed, %{common_name: "Parrot's feather"})

    {:ok, lettuce} =
      ReferenceData.create(Weed, %{common_name: "Water lettuce"})

    {:ok, agent} =
      ReferenceData.create(Agent, %{
        common_name: "Neochetina bruchi",
        code: "6",
        legacy_control_agent_id: 6
      })

    session_conn =
      build_conn()
      |> Plug.Test.init_test_session(%{
        role: "user",
        profile: %{email: "form@example.com", given_name: "Form", picture: ""}
      })

    %{
      conn: session_conn,
      site: site,
      hyacinth: hyacinth,
      azolla: azolla,
      salvinia: salvinia,
      parrot: parrot,
      lettuce: lettuce,
      agent: agent
    }
  end

  test "GET /uploading serves the new survey form app", %{conn: conn} do
    conn = get(conn, ~p"/uploading")

    assert html_response(conn, 200) =~ "survey_forms.js"
    assert html_response(conn, 200) =~ "formOptions"
  end

  test "creates a site inspection with explicit weed statuses", %{
    conn: conn,
    site: site,
    hyacinth: hyacinth,
    azolla: azolla,
    lettuce: lettuce
  } do
    params = %{
      "siteId" => Integer.to_string(site.id),
      "inspectedOn" => "2026-12-01",
      "comments" => "Site inspection from the form",
      "weeds" =>
        Jason.encode!([
          %{"weedId" => Integer.to_string(hyacinth.id), "status" => "present"},
          %{"weedId" => Integer.to_string(azolla.id), "status" => "absent"},
          %{"weedId" => Integer.to_string(lettuce.id), "status" => "not_recorded"}
        ])
    }

    conn = PageController.create_site_inspection(conn, params)
    response = json_response(conn, 200)

    assert response["status"] == "success"

    inspection = Surveys.get_site_inspection!(String.to_integer(response["id"]))
    assert inspection.site_id == site.id
    assert inspection.inspected_on == ~D[2026-12-01]
    assert inspection.comments == "Site inspection from the form"

    statuses =
      inspection.site_inspection_weeds
      |> Enum.map(&{&1.weed_id, &1.status})
      |> Map.new()

    assert statuses[hyacinth.id] == "present"
    assert statuses[azolla.id] == "absent"
    assert statuses[lettuce.id] == "not_recorded"
    assert Repo.aggregate(SiteInspectionWeed, :count) == 3

    assert Enum.any?(Audit.list_events(), fn event ->
             event.entity_type == "site_inspection"
           end)
  end

  test "creates a survey with coverage and a per-weed agent", %{
    conn: conn,
    site: site,
    hyacinth: hyacinth,
    agent: agent
  } do
    params = %{
      "siteId" => Integer.to_string(site.id),
      "surveyedOn" => "2026-12-01",
      "surveyType" => "Post-release evaluation",
      "dataCapturer" => "Form capturer",
      "weather" => "Clear",
      "notes" => "Survey from the form",
      "rows" =>
        Jason.encode!([
          %{
            "weedId" => Integer.to_string(hyacinth.id),
            "coverage" => "<1",
            "agentId" => Integer.to_string(agent.id),
            "notes" => "Agent present"
          }
        ])
    }

    conn = PageController.create_survey(conn, params)
    response = json_response(conn, 200)

    assert response["status"] == "success"

    survey =
      SiteSurvey
      |> Repo.get!(String.to_integer(response["id"]))
      |> Repo.preload(:weed_surveys)

    assert survey.site_id == site.id
    assert survey.surveyed_on == ~D[2026-12-01]
    assert survey.survey_year == 2026
    assert survey.data_capturer == "Form capturer"
    assert survey.created_by == "form@example.com"

    assert [weed_survey] = survey.weed_surveys
    assert weed_survey.weed_id == hyacinth.id
    assert weed_survey.kind == "water_hyacinth"

    estimate =
      Repo.get_by(CoverageEstimate,
        site_survey_id: survey.id,
        weed_id: hyacinth.id
      )

    assert estimate.raw_value == "<1"
    assert is_nil(estimate.percentage_cover)

    link = Repo.get_by(WeedSurveyAgent, weed_survey_id: weed_survey.id)
    assert link.agent_id == agent.id
    assert link.notes == "Agent present"

    assert Enum.any?(Audit.list_events(), fn event ->
             event.entity_type == "weed_survey"
           end)

    assert Enum.any?(Audit.list_events(), fn event ->
             event.entity_type == "coverage_estimate"
           end)
  end

  test "rejects an invalid survey date", %{conn: conn, site: site, hyacinth: hyacinth} do
    params = %{
      "siteId" => Integer.to_string(site.id),
      "surveyedOn" => "not-a-date",
      "rows" =>
        Jason.encode!([
          %{"weedId" => Integer.to_string(hyacinth.id), "coverage" => "12"}
        ])
    }

    conn = PageController.create_survey(conn, params)

    assert json_response(conn, 422)["error"] == "Invalid survey"
    assert Repo.aggregate(SiteSurvey, :count) == 0
  end
end
