defmodule FluffyWeb.SurveyFormTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.{Agent, Implementer, RearingEntity, Weed}
  alias CbcData.Audit
  alias CbcData.Repo
  alias CbcData.Surveys

  alias CbcData.Surveys.{
    CoverageEstimate,
    PlantObservation,
    SiteInspectionWeed,
    SiteSurvey,
    SiteSurveyAgent,
    WeedSurvey,
    WeedSurveyAgent,
    WeevilObservation,
    WhQuadratObservation,
    WhSurvey
  }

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

    {:ok, implementer} =
      ReferenceData.create(Implementer, %{first_name: "Form", last_name: "Implementer"})

    {:ok, rearing_entity} =
      ReferenceData.create(RearingEntity, %{entity_name: "Form rearing institute"})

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
      agent: agent,
      implementer: implementer,
      rearing_entity: rearing_entity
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

  test "attaches photos to a site inspection", %{
    conn: conn,
    site: site,
    hyacinth: hyacinth
  } do
    upload = upload_fixture("site-inspection.jpg", "inspection photo")

    payload = %{
      "siteId" => Integer.to_string(site.id),
      "inspectedOn" => "2026-12-01",
      "comments" => "Photo inspection",
      "weeds" => [
        %{"weedId" => Integer.to_string(hyacinth.id), "status" => "present"}
      ]
    }

    conn =
      PageController.create_site_inspection(conn, %{
        "payload" => Jason.encode!(payload),
        "photos" => [upload]
      })

    response = json_response(conn, 200)
    inspection = Surveys.get_site_inspection!(String.to_integer(response["id"]))

    assert [attachment] = inspection.attachments
    assert attachment.site_inspection_id == inspection.id
    assert attachment.kind == "photo"

    stored_file = Repo.get!(CbcData.Files.StoredFile, attachment.stored_file_id)
    on_exit(fn -> File.rm(CbcData.Files.LocalDisk.path(stored_file.storage_key)) end)
  end

  test "adds survey-level control agents", %{
    conn: conn,
    site: site,
    hyacinth: hyacinth,
    agent: agent
  } do
    payload = %{
      "siteId" => Integer.to_string(site.id),
      "surveyedOn" => "2026-12-01",
      "rows" => [
        %{"weedId" => Integer.to_string(hyacinth.id), "coverage" => "10"}
      ],
      "surveyAgentIds" => [agent.id]
    }

    conn = PageController.create_survey(conn, %{"payload" => Jason.encode!(payload)})
    response = json_response(conn, 200)
    survey_id = String.to_integer(response["id"])

    link = Repo.get_by(SiteSurveyAgent, site_survey_id: survey_id, agent_id: agent.id)
    assert link.kind == "control"
  end

  test "creates a detailed water hyacinth survey", %{
    conn: conn,
    site: site,
    hyacinth: hyacinth,
    agent: agent
  } do
    payload = %{
      "siteId" => Integer.to_string(site.id),
      "weedId" => Integer.to_string(hyacinth.id),
      "surveyedOn" => "2026-12-01",
      "siteCover" => "65",
      "matSampleSize" => "2.5",
      "adultMirids" => "true",
      "approxMirids" => "4",
      "quadrats" => [
        %{
          "quadratNumber" => "1",
          "individualPlants" => "12",
          "aboveLivingBiomass" => "18.5",
          "belowLivingBiomass" => "4.2",
          "deadBiomass" => "1.1"
        }
      ],
      "plants" => [
        %{
          "plantNumber" => "1",
          "longestPetiole" => "42",
          "leaf2PetioleLength" => "30",
          "leaf2Area" => "120",
          "leaf2Scars" => "3",
          "leaf2Mines" => "1",
          "miteLeaf5Damage" => "10",
          "miridLeaf4Damage" => "5",
          "maxRootLength" => "20",
          "numRamets" => "2",
          "numFlowers" => "1",
          "numLeaves" => "6"
        }
      ],
      "weevils" => [
        %{
          "agentId" => Integer.to_string(agent.id),
          "present" => "true",
          "feedingScars" => "4",
          "larvaeInstar1" => "2",
          "petiolesMined" => "1"
        }
      ],
      "moth" => [],
      "mites" => [],
      "mirids" => [],
      "pathogens" => []
    }

    conn = PageController.create_water_hyacinth(conn, %{"payload" => Jason.encode!(payload)})
    response = json_response(conn, 200)

    survey = Repo.get!(SiteSurvey, String.to_integer(response["id"]))
    weed_survey = Repo.get_by!(WeedSurvey, site_survey_id: survey.id, weed_id: hyacinth.id)
    assert weed_survey.kind == "water_hyacinth"

    wh_survey = Repo.get_by!(WhSurvey, weed_survey_id: weed_survey.id)
    assert Decimal.equal?(wh_survey.site_cover, Decimal.new("65"))

    quadrat = Repo.get_by!(WhQuadratObservation, wh_survey_id: wh_survey.id)
    assert quadrat.individual_plants == 12
    assert Decimal.equal?(quadrat.above_living_biomass, Decimal.new("18.5"))

    plant = Repo.get_by!(PlantObservation, wh_survey_id: wh_survey.id)
    assert plant.plant_number == 1
    assert plant.leaf2_scars == 3

    agent_survey =
      Repo.get_by!(CbcData.Surveys.WhAgentSurvey, wh_survey_id: wh_survey.id)

    weevil = Repo.get_by!(WeevilObservation, wh_agents_survey_id: agent_survey.id)
    assert weevil.agent_id == agent.id
    assert weevil.feeding_scars == 4
  end

  test "creates an agent release with reference records and photos", %{
    conn: conn,
    site: site,
    agent: agent,
    implementer: implementer,
    rearing_entity: rearing_entity
  } do
    upload = upload_fixture("release.jpg", "release photo")

    payload = %{
      "siteId" => Integer.to_string(site.id),
      "agentId" => Integer.to_string(agent.id),
      "releaseYear" => "2025",
      "numberReleased" => "500",
      "contactName" => "Release contact",
      "implementerId" => Integer.to_string(implementer.id),
      "rearingEntityId" => Integer.to_string(rearing_entity.id),
      "notes" => "Release notes"
    }

    conn =
      PageController.create_agent_release(conn, %{
        "payload" => Jason.encode!(payload),
        "photos" => [upload]
      })

    response = json_response(conn, 200)

    release =
      Repo.get!(CbcData.Surveys.AgentRelease, String.to_integer(response["id"]))

    assert release.release_year == 2025
    assert release.number_released == 500
    assert release.implementer_id == implementer.id
    assert release.rearing_entity_id == rearing_entity.id

    attachment = Repo.get_by!(CbcData.Files.Attachment, agent_release_id: release.id)
    stored_file = Repo.get!(CbcData.Files.StoredFile, attachment.stored_file_id)
    on_exit(fn -> File.rm(CbcData.Files.LocalDisk.path(stored_file.storage_key)) end)
  end

  test "creates and updates a site without exposing hierarchy", %{conn: conn} do
    create_payload = %{
      "siteName" => "New form site",
      "locationName" => "New form locality",
      "latitude" => "-29.5",
      "longitude" => "30.5",
      "waterBody" => "Form dam",
      "province" => "KwaZulu-Natal"
    }

    conn = PageController.save_site(conn, %{"payload" => Jason.encode!(create_payload)})
    response = json_response(conn, 200)
    site_id = String.to_integer(response["id"])

    site = Repo.get!(CbcData.ReferenceData.Site, site_id) |> Repo.preload(:location)
    assert site.name == "New form site"
    assert site.water_body == "Form dam"
    assert site.location.name == "New form locality"
    assert site.coordinates.coordinates == {30.5, -29.5}

    update_payload = %{
      "siteId" => Integer.to_string(site_id),
      "siteName" => "Renamed form site",
      "locationName" => "New form locality",
      "waterBody" => "Form dam"
    }

    update_conn =
      build_conn()
      |> Plug.Test.init_test_session(%{
        role: "user",
        profile: %{email: "form@example.com", given_name: "Form", picture: ""}
      })

    conn = PageController.save_site(update_conn, %{"payload" => Jason.encode!(update_payload)})
    assert json_response(conn, 200)["status"] == "success"

    updated = Repo.get!(CbcData.ReferenceData.Site, site_id)
    assert updated.name == "Renamed form site"
  end

  defp upload_fixture(filename, contents) do
    path =
      Path.join(
        System.tmp_dir!(),
        "cbc-form-upload-#{System.unique_integer([:positive])}-#{filename}"
      )

    File.write!(path, contents)

    on_exit(fn -> File.rm(path) end)

    %Plug.Upload{
      path: path,
      filename: filename,
      content_type: "image/jpeg"
    }
  end
end
