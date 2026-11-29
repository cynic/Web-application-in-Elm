alias CbcData.Geography
alias CbcData.Geography.{AdministrativeUnit, AdministrativeUnitVersion}
alias CbcData.ReferenceData

alias CbcData.ReferenceData.{
  Agent,
  LeafDamageScale,
  PlantPhenostage,
  Program,
  Surveyor,
  Weed
}

alias CbcData.Repo
alias CbcData.Surveys
alias CbcData.Surveys.SiteSurvey

audit = %{source: "system", actor_email: "seed@cbc.local"}

{:ok, surveyor} =
  case Repo.get_by(Surveyor, name: "Seed Surveyor") do
    nil ->
      ReferenceData.create(Surveyor, %{name: "Seed Surveyor", email: "seed@cbc.local"}, audit)

    existing ->
      {:ok, existing}
  end

{:ok, _weed} =
  case Repo.get_by(Weed, scientific_name: "Pontederia crassipes") do
    nil ->
      ReferenceData.create(
        Weed,
        %{common_name: "Water hyacinth", scientific_name: "Pontederia crassipes"},
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, _agent} =
  case Repo.get_by(Agent, scientific_name: "Neochetina bruchi") do
    nil ->
      ReferenceData.create(
        Agent,
        %{common_name: "Water hyacinth weevil", scientific_name: "Neochetina bruchi"},
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, _stage} =
  case Repo.get_by(PlantPhenostage, code: "A") do
    nil ->
      ReferenceData.create(
        PlantPhenostage,
        %{code: "A", classification: "Short", description: "Small healthy plants"},
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, _scale} =
  case Repo.get_by(LeafDamageScale, code: "A") do
    nil ->
      ReferenceData.create(
        LeafDamageScale,
        %{code: "A", description: "0% leaf area damage"},
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, _program} =
  case Repo.get_by(Program, kind: "program", code: "SEED") do
    nil ->
      ReferenceData.create(
        Program,
        %{kind: "program", code: "SEED", name: "Seed programme"},
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, location} =
  case Repo.get_by(CbcData.ReferenceData.Location, name: "Midmar Dam") do
    nil ->
      Geography.create_location(
        %{
          name: "Midmar Dam",
          nickname: "Midmar",
          coordinates: %Geo.Point{coordinates: {30.0, -29.0}, srid: 4326}
        },
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, site} =
  case Repo.get_by(CbcData.ReferenceData.Site,
         location_id: location.id,
         name: "Midmar Dam north shore"
       ) do
    nil ->
      Geography.create_site(
        %{
          location_id: location.id,
          name: "Midmar Dam north shore",
          resolution_status: "verified"
        },
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, municipality} =
  case Repo.get_by(AdministrativeUnit, level: "municipality", code: "KZN225") do
    nil ->
      Geography.create_administrative_unit(
        %{level: "municipality", code: "KZN225", current_name: "uMngeni"},
        audit
      )

    existing ->
      {:ok, existing}
  end

{:ok, version} =
  case Repo.get_by(AdministrativeUnitVersion, unit_id: municipality.id, name: "uMngeni") do
    nil ->
      Geography.create_unit_version(
        %{unit_id: municipality.id, name: "uMngeni", valid_from: ~D[2016-08-03]},
        audit
      )

    existing ->
      {:ok, existing}
  end

case Repo.get_by(CbcData.Geography.LocationHierarchyAssignment,
       location_id: location.id,
       level: "municipality",
       administrative_unit_version_id: version.id
     ) do
  nil ->
    Geography.assign_location(
      %{
        location_id: location.id,
        level: "municipality",
        administrative_unit_version_id: version.id,
        valid_from: ~D[2016-08-03],
        method: "legacy",
        source: "seed"
      },
      audit
    )

  _existing ->
    :ok
end

case Repo.get_by(SiteSurvey, legacy_survey_id: "seed-1") do
  nil ->
    Surveys.create_site_survey(
      %{
        location_id: location.id,
        site_id: site.id,
        surveyor_id: surveyor.id,
        surveyed_on: ~D[2026-02-01],
        survey_year: 2026,
        date_precision: "exact",
        legacy_survey_id: "seed-1",
        source: "system"
      },
      audit
    )

  _existing ->
    :ok
end

IO.puts("CBC seed data is ready.")
