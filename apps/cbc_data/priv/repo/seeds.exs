defmodule CbcSeedGeo do
  alias CbcData.Geography
  alias CbcData.Geography.{AdministrativeUnit, AdministrativeUnitVersion}
  alias CbcData.Geography.LocationHierarchyAssignment
  alias CbcData.Repo

  def unit(attrs, audit) do
    case Repo.get_by(AdministrativeUnit, level: attrs.level, code: attrs.code) do
      nil -> Geography.create_administrative_unit(attrs, audit)
      existing -> {:ok, existing}
    end
  end

  def version(attrs, audit) do
    case Repo.get_by(AdministrativeUnitVersion, unit_id: attrs.unit_id, name: attrs.name) do
      nil -> Geography.create_unit_version(attrs, audit)
      existing -> {:ok, existing}
    end
  end

  def assign(attrs, audit) do
    case Repo.get_by(LocationHierarchyAssignment,
           location_id: attrs.location_id,
           level: attrs.level,
           administrative_unit_version_id: attrs.administrative_unit_version_id
         ) do
      nil -> Geography.assign_location(attrs, audit)
      existing -> {:ok, existing}
    end
  end
end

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

{:ok, africa} =
  CbcSeedGeo.unit(%{level: "continent", code: "AF", current_name: "Africa"}, audit)

{:ok, africa_version} =
  CbcSeedGeo.version(
    %{unit_id: africa.id, name: "Africa", valid_from: ~D[1994-01-01]},
    audit
  )

{:ok, south_africa} =
  CbcSeedGeo.unit(%{level: "country", code: "ZA", current_name: "South Africa"}, audit)

{:ok, south_africa_version} =
  CbcSeedGeo.version(
    %{
      unit_id: south_africa.id,
      name: "South Africa",
      valid_from: ~D[1994-01-01],
      parent_unit_version_id: africa_version.id
    },
    audit
  )

{:ok, kzn} =
  CbcSeedGeo.unit(
    %{level: "region", code: "KZN", current_name: "KwaZulu-Natal"},
    audit
  )

{:ok, kzn_version} =
  CbcSeedGeo.version(
    %{
      unit_id: kzn.id,
      name: "KwaZulu-Natal",
      valid_from: ~D[1994-01-01],
      parent_unit_version_id: south_africa_version.id
    },
    audit
  )

{:ok, district} =
  CbcSeedGeo.unit(
    %{level: "district", code: "DC22", current_name: "uMgungundlovu"},
    audit
  )

{:ok, district_version} =
  CbcSeedGeo.version(
    %{
      unit_id: district.id,
      name: "uMgungundlovu",
      valid_from: ~D[1994-01-01],
      parent_unit_version_id: kzn_version.id
    },
    audit
  )

{:ok, municipality} =
  CbcSeedGeo.unit(
    %{level: "municipality", code: "KZN225", current_name: "uMngeni"},
    audit
  )

{:ok, municipality_version} =
  CbcSeedGeo.version(
    %{
      unit_id: municipality.id,
      name: "uMngeni",
      valid_from: ~D[2016-08-03],
      parent_unit_version_id: district_version.id
    },
    audit
  )

for {level, version} <- [
      {"continent", africa_version},
      {"country", south_africa_version},
      {"region", kzn_version},
      {"district", district_version},
      {"municipality", municipality_version}
    ] do
  CbcSeedGeo.assign(
    %{
      location_id: location.id,
      level: level,
      administrative_unit_version_id: version.id,
      valid_from: ~D[2016-08-03],
      method: "legacy",
      source: "seed"
    },
    audit
  )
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

# Reference data used by the survey forms.
for name <- ["Azolla", "Water hyacinth", "Salvinia molesta", "Parrot's feather", "Water lettuce"] do
  case Repo.get_by(Weed, common_name: name) || Repo.get_by(Weed, scientific_name: name) do
    nil -> ReferenceData.create(Weed, %{common_name: name}, audit)
    existing -> {:ok, existing}
  end
end

for {id, name} <- [
      {1, "Stenopelmus"},
      {2, "Cyrtobagous"},
      {3, "Lysathia"},
      {4, "Neochetina eichorniae"},
      {5, "Neohydronomus"},
      {6, "Neochetina bruchi"},
      {7, "Hydrelia"},
      {8, "Eccritotarsus catarinensis (Peru)"},
      {9, "Niphograpta albiguttalis"},
      {10, "Orthogalumna terebrantis"},
      {11, "Cercospora sp."},
      {12, "Acremonium zonatum"},
      {13, "Neochetina sp."},
      {14, "Aceria"},
      {15, "Alternaria"},
      {16, "Eccritotarsus catarinensis (Brazil)"},
      {17, "Neochetina spp"},
      {18, "Eccritotarsus catarinensis (strain?)"},
      {19, "Megamellus scutellaris"}
    ] do
  case Repo.get_by(Agent, legacy_control_agent_id: id) ||
         Repo.get_by(Agent, common_name: name) ||
         Repo.get_by(Agent, scientific_name: name) do
    nil ->
      ReferenceData.create(
        Agent,
        %{
          common_name: name,
          code: Integer.to_string(id),
          legacy_control_agent_id: id
        },
        audit
      )

    existing ->
      if is_nil(existing.legacy_control_agent_id) do
        existing
        |> Ecto.Changeset.change(%{
          code: Integer.to_string(id),
          legacy_control_agent_id: id
        })
        |> Repo.update()
      else
        {:ok, existing}
      end
  end
end

IO.puts("CBC seed data is ready.")
