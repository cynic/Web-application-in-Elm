defmodule CbcData.FormOptions do
  @moduledoc """
  Reference data supplied to the new survey forms.

  The form boundary deliberately exposes only what an operator needs: existing
  sites, weed names, biocontrol-agent codes, and the small set of weeds used by
  the historic site-inspection sheet.
  """

  import Ecto.Query

  alias CbcData.ReferenceData.{Agent, Site, Weed}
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
      siteInspectionWeeds: Enum.filter(weeds, &site_inspection_weed?/1),
      agents: agent_options(),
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
        latitude: site.legacy_latitude,
        longitude: site.legacy_longitude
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

  defp site_inspection_weed?(weed) do
    MapSet.member?(@site_inspection_weed_names, normalize_name(weed.name)) or
      MapSet.member?(@site_inspection_weed_names, normalize_name(weed.scientificName))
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
