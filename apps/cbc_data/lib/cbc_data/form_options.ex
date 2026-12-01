defmodule CbcData.FormOptions do
  @moduledoc """
  Reference data supplied to the new survey forms.

  The form boundary deliberately exposes only what an operator needs: existing
  sites, weed names, biocontrol-agent codes, and the small set of weeds used by
  the historic site-inspection sheet.
  """

  import Ecto.Query

  alias CbcData.ReferenceData.{
    Agent,
    Implementer,
    LeafDamageScale,
    PlantPhenostage,
    RearingEntity,
    Site,
    Weed
  }

  alias CbcData.Repo

  @site_inspection_weed_names MapSet.new([
                                "azolla",
                                "eichhorniacrassipes",
                                "parrotsfeather",
                                "pontederiacrassipes",
                                "salviniamolesta",
                                "waterhyacinth",
                                "waterlettuce"
                              ])

  @survey_types [
    "General survey",
    "Post-release evaluation",
    "Pre-release survey",
    "Monitoring"
  ]

  def all do
    weeds = weed_options()

    %{
      sites: site_options(),
      weeds: weeds,
      waterHyacinthWeed: Enum.find(weeds, &water_hyacinth?/1),
      siteInspectionWeeds: Enum.filter(weeds, &site_inspection_weed?/1),
      agents: agent_options(),
      implementers: implementer_options(),
      rearingEntities: rearing_entity_options(),
      plantPhenostages: phenostage_options(),
      leafDamageScales: leaf_damage_scale_options(),
      surveyTypes: @survey_types
    }
  end

  defp site_options do
    Site
    |> preload(:location)
    |> order_by([site], asc: site.name)
    |> Repo.all()
    |> Enum.map(fn site ->
      %{
        id: site.id,
        name: site.name,
        legacySiteId: site.legacy_site_id,
        location: site.location && site.location.name,
        locationName: site.location && site.location.name,
        province: site.legacy_province,
        waterBody: site.water_body,
        riverSystem: site.river_system,
        countryId: site.legacy_country_id,
        regionId: site.legacy_region_id,
        municipalityId: site.legacy_municipality_id,
        qdgc: site.qdgc,
        contactText: site.contact_text,
        comments: site.comments,
        latitude: effective_coordinate(site, :lat),
        longitude: effective_coordinate(site, :lon)
      }
    end)
  end

  defp weed_options do
    Weed
    |> order_by([weed], asc: weed.common_name, asc: weed.scientific_name)
    |> Repo.all()
    |> Enum.map(fn weed ->
      %{
        id: weed.id,
        name: weed.common_name || weed.scientific_name || "Unknown weed",
        scientificName: weed.scientific_name,
        kind: weed_kind(weed.common_name || weed.scientific_name)
      }
    end)
  end

  defp agent_options do
    Agent
    |> order_by([agent], asc: agent.legacy_control_agent_id, asc: agent.common_name)
    |> Repo.all()
    |> Enum.map(fn agent ->
      %{
        id: agent.id,
        code: agent.code || legacy_code(agent),
        name: agent.common_name || agent.scientific_name || "Unknown agent",
        scientificName: agent.scientific_name
      }
    end)
  end

  defp implementer_options do
    Implementer
    |> order_by([implementer], asc: implementer.last_name, asc: implementer.first_name)
    |> Repo.all()
    |> Enum.map(fn implementer ->
      name =
        [implementer.first_name, implementer.last_name]
        |> Enum.reject(&is_nil/1)
        |> Enum.join(" ")

      %{
        id: implementer.id,
        name: if(name == "", do: implementer.organisation, else: name),
        organisation: implementer.organisation
      }
    end)
  end

  defp rearing_entity_options do
    RearingEntity
    |> order_by([entity], asc: entity.entity_name)
    |> Repo.all()
    |> Enum.map(fn entity -> %{id: entity.id, name: entity.entity_name} end)
  end

  defp phenostage_options do
    PlantPhenostage
    |> order_by([stage], asc: stage.code)
    |> Repo.all()
    |> Enum.map(fn stage -> %{id: stage.id, code: stage.code, description: stage.description} end)
  end

  defp leaf_damage_scale_options do
    LeafDamageScale
    |> order_by([scale], asc: scale.code)
    |> Repo.all()
    |> Enum.map(fn scale -> %{id: scale.id, code: scale.code, description: scale.description} end)
  end

  defp effective_coordinate(%Site{} = site, :lat) do
    site.legacy_latitude ||
      point_coordinate(site.coordinates, :lat) ||
      point_coordinate(site.location && site.location.coordinates, :lat)
  end

  defp effective_coordinate(%Site{} = site, :lon) do
    site.legacy_longitude ||
      point_coordinate(site.coordinates, :lon) ||
      point_coordinate(site.location && site.location.coordinates, :lon)
  end

  defp point_coordinate(%Geo.Point{coordinates: {lon, _lat}}, :lon), do: lon
  defp point_coordinate(%Geo.Point{coordinates: {_lon, lat}}, :lat), do: lat
  defp point_coordinate(_point, _axis), do: nil

  defp site_inspection_weed?(weed) do
    MapSet.member?(@site_inspection_weed_names, normalize_name(weed.name)) or
      MapSet.member?(@site_inspection_weed_names, normalize_name(weed.scientificName))
  end

  defp water_hyacinth?(weed) do
    name = normalize_name(weed.name)
    scientific_name = normalize_name(weed.scientificName)

    String.contains?(name, "waterhyacinth") or
      String.contains?(name, "eichhornia") or
      String.contains?(name, "pontederia") or
      String.contains?(scientific_name, "eichhornia") or
      String.contains?(scientific_name, "pontederia")
  end

  defp normalize_name(nil), do: ""

  defp normalize_name(name) do
    name
    |> String.downcase()
    |> String.replace(~r/[^a-z0-9]/, "")
  end

  defp legacy_code(%Agent{legacy_control_agent_id: id}) when is_integer(id), do: to_string(id)
  defp legacy_code(_agent), do: nil

  defp weed_kind(name), do: CbcData.Surveys.infer_kind(name)
end
