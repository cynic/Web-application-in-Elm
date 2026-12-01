defmodule CbcData.SchemaRevisionTest do
  use CbcData.DataCase, async: true

  alias CbcData.Files
  alias CbcData.Files.{Attachment, StoredFile}
  alias CbcData.Compat
  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.{Agent, SurveyProtocol, Weed, WeedAlias}
  alias CbcData.ReferenceData.Location
  alias CbcData.Surveys
  alias CbcData.Surveys.{SiteInspection, SiteInspectionWeed, WhQuadratObservation}

  defp site_fixture do
    {:ok, location} =
      Geography.create_location(%{
        name: "Schema lake",
        latitude_width: 0.25,
        longitude_width: 0.5,
        qdgc: "3029AB",
        map_name: "Schema map",
        map_zoom: 5
      })

    {:ok, site} =
      Geography.create_site(%{
        location_id: location.id,
        name: "Schema site",
        water_body: "Schema dam",
        river_system: "Schema river",
        legacy_country_id: "ZA",
        legacy_region_id: "ZA-KZN",
        legacy_municipality_id: "KZN225",
        qdgc: "3029AB",
        coordinates: %Geo.Point{coordinates: {30.0, -29.0}, srid: 4326}
      })

    {location, site}
  end

  defp survey_fixture do
    {location, site} = site_fixture()
    {:ok, weed} = ReferenceData.create(Weed, %{common_name: "Water hyacinth"})

    {:ok, survey} =
      Surveys.create_site_survey(%{
        location_id: location.id,
        site_id: site.id,
        surveyed_on: ~D[2026-02-01],
        survey_year: 2026,
        date_precision: "exact",
        legacy_survey_id: "schema-fixture"
      })

    {location, site, weed, survey}
  end

  test "stores optional site and location metadata" do
    {location, site} = site_fixture()

    assert Repo.get!(Location, location.id).latitude_width == 0.25
    assert Repo.get!(Location, location.id).qdgc == "3029AB"

    loaded = Repo.get!(CbcData.ReferenceData.Site, site.id)
    assert loaded.water_body == "Schema dam"
    assert loaded.river_system == "Schema river"
    assert loaded.legacy_country_id == "ZA"
    assert loaded.legacy_region_id == "ZA-KZN"
    assert loaded.legacy_municipality_id == "KZN225"
    assert loaded.qdgc == "3029AB"
    assert loaded.coordinates.coordinates == {30.0, -29.0}
  end

  test "stores explicit site-inspection weed presence and absence" do
    {_location, site, weed, _survey} = survey_fixture()

    assert {:ok, inspection} =
             Surveys.create_site_inspection(%{
               site_id: site.id,
               inspected_on: ~D[2026-02-02],
               legacy_inspection_id: "inspection-1"
             })

    assert {:ok, observation} =
             Surveys.create_site_inspection_weed(%{
               site_inspection_id: inspection.id,
               weed_id: weed.id,
               status: "absent",
               legacy_inspection_weed_id: 9
             })

    assert observation.status == "absent"
    assert observation.legacy_inspection_weed_id == 9

    assert {:error, changeset} =
             Surveys.create_site_inspection_weed(%{
               site_inspection_id: inspection.id,
               weed_id: weed.id,
               status: "maybe"
             })

    assert changeset.errors[:status]
    assert %SiteInspection{} = Surveys.get_site_inspection!(inspection.id)
    assert %SiteInspectionWeed{} = Repo.get!(SiteInspectionWeed, observation.id)

    assert Enum.any?(Compat.list("SiteInspections"), fn row ->
             row["siteInspectionId"] == "inspection-1" and row["wh"] == false
           end)

    assert Enum.any?(Compat.list("SiteInspectionWeeds"), fn row ->
             row["siteInspectionWeedId"] == 9 and row["status"] == false
           end)
  end

  test "allows bounded legacy coverage with a raw value" do
    {_location, _site, weed, survey} = survey_fixture()

    assert {:ok, estimate} =
             Surveys.create_coverage_estimate(%{
               site_survey_id: survey.id,
               weed_id: weed.id,
               raw_value: "<1"
             })

    assert estimate.percentage_cover == nil
    assert estimate.raw_value == "<1"

    assert {:error, changeset} =
             Surveys.create_coverage_estimate(%{
               site_survey_id: survey.id,
               weed_id: weed.id
             })

    assert changeset.errors[:percentage_cover]
  end

  test "resolves a weed through an alias" do
    {:ok, protocol} =
      ReferenceData.create(SurveyProtocol, %{
        code: "water_hyacinth",
        name: "Water hyacinth survey",
        form_key: "water_hyacinth",
        kind: "weed"
      })

    {:ok, weed} =
      ReferenceData.create(Weed, %{
        common_name: "Water hyacinth",
        survey_protocol_id: protocol.id
      })

    assert {:ok, _alias} =
             ReferenceData.create(WeedAlias, %{
               weed_id: weed.id,
               alias: "Hyacinth alias",
               alias_type: "legacy"
             })

    params = %{
      "geospatialCoordinates" => %{"type" => "Point", "coordinates" => [30.1, -29.1]},
      "site" => "Alias resolution site",
      "date" => "11/30/2026",
      "weed" => "Hyacinth alias"
    }

    assert {:ok, survey} = Surveys.create_from_legacy_params(params)
    loaded = Surveys.get_site_survey!(survey.id)
    assert [weed_survey] = loaded.weed_surveys
    assert weed_survey.weed_id == weed.id
  end

  test "stores release year, agent contact text, and per-weed agents" do
    {_location, site, weed, survey} = survey_fixture()

    {:ok, agent} =
      ReferenceData.create(Agent, %{
        common_name: "Neochetina bruchi",
        code: "6",
        legacy_control_agent_id: 6
      })

    assert {:ok, release} =
             Surveys.create_agent_release(%{
               site_id: site.id,
               agent_id: agent.id,
               release_year: 2025,
               number_released: 500,
               contact_name: "Release contact",
               legacy_agent_text: "N. bruchi"
             })

    assert release.release_year == 2025
    assert release.contact_name == "Release contact"
    assert agent.code == "6"

    assert {:ok, survey_agent} =
             Surveys.create_site_survey_agent(%{
               site_survey_id: survey.id,
               agent_id: agent.id,
               kind: "control",
               legacy_link_id: 42
             })

    assert survey_agent.legacy_link_id == 42

    assert {:ok, weed_survey} =
             Surveys.create_weed_survey(%{
               site_survey_id: survey.id,
               weed_id: weed.id,
               kind: "water_hyacinth"
             })

    assert {:ok, link} =
             Surveys.create_weed_survey_agent(%{
               weed_survey_id: weed_survey.id,
               agent_id: agent.id,
               notes: "Observed on survey",
               legacy_swaid: 7
             })

    assert link.notes == "Observed on survey"
    assert link.legacy_swaid == 7

    assert Enum.any?(Compat.list("SurveyWeedAgent"), fn row ->
             row["swaid"] == "7" and row["controlAgentId"] == "6"
           end)

    assert Enum.any?(Compat.list("SurveyControlAgents"), fn row ->
             row["id"] == "42" and row["controlAgentId"] == "6"
           end)

    assert Enum.any?(Compat.list("ControlAgents"), fn row ->
             row["controlAgentId"] == "6" and row["code"] == "6"
           end)
  end

  test "stores WH quadrat numbers and per-plant damage fields" do
    {_location, _site, weed, survey} = survey_fixture()
    {:ok, agent} = ReferenceData.create(Agent, %{common_name: "Neochetina bruchi"})

    assert {:ok, weed_survey} =
             Surveys.create_weed_survey(%{
               site_survey_id: survey.id,
               weed_id: weed.id,
               kind: "water_hyacinth"
             })

    assert {:ok, wh_survey} =
             Surveys.create_wh_survey(%{
               weed_survey_id: weed_survey.id,
               notes: "WH field notes"
             })

    assert {:ok, quadrat} =
             Repo.insert(
               WhQuadratObservation.changeset(%WhQuadratObservation{}, %{
                 wh_survey_id: wh_survey.id,
                 quadrat_number: 1,
                 individual_plants: 12
               })
             )

    assert quadrat.quadrat_number == 1

    assert {:ok, plant} =
             Repo.insert(
               CbcData.Surveys.PlantObservation.changeset(
                 %CbcData.Surveys.PlantObservation{},
                 %{
                   wh_survey_id: wh_survey.id,
                   leaf2_scars: 3,
                   leaf2_mines: 1,
                   mite_leaf5_damage: Decimal.new("12.5"),
                   damage_notes: "p"
                 }
               )
             )

    assert plant.leaf2_scars == 3
    assert plant.mite_leaf5_damage == Decimal.new("12.5")

    assert agent.id
  end

  test "stores photo caption, source path, and legacy image number" do
    {_location, _site, _weed, survey} = survey_fixture()

    assert {:ok, file} =
             Files.store("schema photo", "schema.jpg",
               kind: "photo",
               caption: "Site photo",
               source_path: "C:\\surveys\\schema.jpg"
             )

    assert %StoredFile{} = file
    assert file.caption == "Site photo"
    assert file.source_path == "C:\\surveys\\schema.jpg"

    assert {:ok, attachment} =
             Repo.insert(
               Attachment.changeset(%Attachment{}, %{
                 stored_file_id: file.id,
                 site_survey_id: survey.id,
                 kind: "photo",
                 legacy_image_number: 17
               })
             )

    assert attachment.legacy_image_number == 17

    on_exit(fn -> File.rm(Files.LocalDisk.path(file.storage_key)) end)
  end
end
