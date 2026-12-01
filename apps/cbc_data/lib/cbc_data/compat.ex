defmodule CbcData.Compat do
  @moduledoc """
  Legacy-shaped JSON projections for the existing Elm applications.

  The canonical schema remains normalized; this module is the boundary that
  preserves the camelCase API shape during the Mongo-to-SQL transition.
  """

  import Ecto.Query

  alias CbcData.Geography
  alias CbcData.Geography.AdministrativeUnit
  alias CbcData.Geography.AdministrativeUnitVersion
  alias CbcData.Geography.LocationHierarchyAssignment
  alias CbcData.ReferenceData.Agent
  alias CbcData.ReferenceData.Implementer
  alias CbcData.ReferenceData.Location
  alias CbcData.ReferenceData.Program
  alias CbcData.ReferenceData.Site
  alias CbcData.ReferenceData.Weed
  alias CbcData.Repo
  alias CbcData.Surveys.AgentRelease
  alias CbcData.Surveys.SiteInspection
  alias CbcData.Surveys.SiteInspectionWeed
  alias CbcData.Surveys.SiteSurvey
  alias CbcData.Surveys.SiteSurveyAgent
  alias CbcData.Surveys.WeedSurvey

  @survey_preloads [
    :location,
    :site,
    :surveyor,
    :coverage_estimates,
    :other_weeds_present,
    :attachments,
    weed_surveys: [
      :weed,
      :water_lettuce_survey,
      :azolla_survey,
      :salvinia_survey,
      :parrots_feather_survey,
      weed_survey_agents: :agent,
      wh_survey: [
        :wh_quadrat_observations,
        :plant_observations,
        wh_agent_surveys: [
          :moth_observations,
          :weevil_observations,
          :mite_observations,
          :mirid_observations,
          :pathogen_observations
        ]
      ]
    ],
    site_survey_agents: :agent
  ]

  def list("Surveys"), do: surveys([])
  def list("Locations"), do: Repo.all(Location) |> Enum.map(&location/1)
  def list("Sites"), do: Repo.all(Site) |> Repo.preload(:location) |> Enum.map(&site/1)
  def list("Implementers"), do: Repo.all(Implementer) |> Enum.map(&implementer/1)
  def list("WeedNames"), do: Repo.all(Weed) |> Enum.map(&weed/1)
  def list("ControlAgents"), do: Repo.all(Agent) |> Enum.map(&agent/1)
  def list("Programs"), do: programs("program")
  def list("BAR"), do: programs("bar")
  def list("Continents"), do: units("continent")
  def list("Countries"), do: units("country")
  def list("Regions"), do: units("region")
  def list("Districts"), do: units("district")
  def list("SurveyWeedAgent"), do: survey_weed_agents()
  def list("SurveyControlAgents"), do: survey_control_agents()
  def list("SiteInspections"), do: site_inspections()
  def list("SiteInspectionWeeds"), do: site_inspection_weeds()

  def list(_collection), do: []

  def list("Surveys", opts), do: surveys(opts)

  def search(collection, search_text) do
    documents = list(collection)
    search_text = String.trim(search_text)

    if search_text == "" do
      documents
    else
      needle = String.downcase(search_text)

      Enum.filter(documents, fn document ->
        Enum.any?(document, fn {_key, value} ->
          value
          |> searchable()
          |> String.downcase()
          |> String.contains?(needle)
        end)
      end)
    end
  end

  def get("Surveys", reference) do
    case find_survey(reference) do
      {:ok, survey} -> {:ok, site_survey_summary(survey)}
      :error -> :error
    end
  end

  def get(collection, id) do
    case list(collection) do
      [] ->
        :error

      documents ->
        case Enum.find(documents, &(&1["_id"] == to_string(id))) do
          nil -> :error
          document -> {:ok, document}
        end
    end
  end

  def survey_details(reference) do
    with {:ok, survey} <- find_survey(reference) do
      location = association_one(survey, :location)
      site = association_one(survey, :site)
      as_of = survey.surveyed_on || Date.utc_today()

      geography_as_of = hierarchy_map(location && location.id, as_of)
      geography_current = hierarchy_map(location && location.id, Date.utc_today())

      attachments = association(survey, :attachments)
      survey_data = site_survey_summary(survey)

      {:ok,
       %{
         survey: survey_data,
         siteStatus: site_status(site),
         site: site_fields(site, location, geography_as_of),
         location: location_fields(location),
         geography: geography_as_of,
         geographyAsOf: geography_as_of,
         geographyCurrent: geography_current,
         hierarchyChanged: geography_as_of != geography_current,
         controlAgents: control_agents(survey),
         weedAgentLinks: weed_agent_links(survey),
         measurements: measurements(survey),
         measurementReadings: measurement_readings(survey),
         images: attachment_links(attachments, "photo", "/image/"),
         publications: attachment_links(attachments, "publication", "/publication/")
       }}
    end
  end

  def approve_survey(reference, actor_email, audit \\ %{}) do
    with {:ok, survey} <- find_survey(reference) do
      CbcData.Surveys.approve_site_survey(
        survey,
        actor_email,
        audit
        |> Map.put_new(:source, "web")
        |> Map.put_new(:actor_email, actor_email)
      )
    end
  end

  def site_survey_summary(%SiteSurvey{} = survey) do
    location = association_one(survey, :location)
    site = association_one(survey, :site)
    weeds = survey_weeds(survey)

    hierarchy =
      hierarchy_map(location && location.id, survey.surveyed_on || Date.utc_today())

    attachments = association(survey, :attachments)

    %{
      "_id" => to_string(survey.id),
      "id" => to_string(survey.id),
      "surveyId" => survey.legacy_survey_id || to_string(survey.id),
      "date" => format_date(survey.surveyed_on),
      "year" => survey.survey_year && to_string(survey.survey_year),
      "datePrecision" => survey.date_precision,
      "siteId" => site && (site.legacy_site_id || to_string(survey.site_id)),
      "site" => site && site.name,
      "sitename" => site && site.name,
      "location" => location && location.name,
      "province" => get_in(hierarchy, ["region", "name"]),
      "country" => get_in(hierarchy, ["country", "name"]),
      "surveyType" => survey.survey_type || weed_kind(survey),
      "weed" => List.first(weeds),
      "weeds" => Enum.join(weeds, ", "),
      "remarks" => survey.notes,
      "notes" => survey.notes,
      "description" => location && location.notes,
      "weather" => survey.weather,
      "dataCapturer" => survey.data_capturer,
      "userLogin" => survey.created_by,
      "createdBy" => survey.created_by,
      "percentCover" => percent_cover(survey),
      "percentDamage" => percent_damage(survey),
      "hyacinthMeasurements" => if(wh_survey(survey), do: "true", else: nil),
      "approved" => survey.approved,
      "approvedBy" => survey.approved_by,
      "approvedAt" => format_datetime(survey.approved_at),
      "photos" => attachment_ids(attachments, "photo"),
      "publications" => attachment_ids(attachments, "publication")
    }
  end

  def location(%Location{} = location) do
    %{
      "_id" => to_string(location.id),
      "id" => to_string(location.id),
      "locationId" => location.legacy_location_id || to_string(location.id),
      "location" => location.name,
      "name" => location.name,
      "nickname" => location.nickname,
      "latitude" => coordinate(location.coordinates, :lat),
      "longitude" => coordinate(location.coordinates, :lon),
      "coordinates" => format_point(location.coordinates),
      "approved" => true
    }
  end

  def site(%Site{} = site) do
    %{
      "_id" => to_string(site.id),
      "id" => to_string(site.id),
      "siteId" => site.legacy_site_id || to_string(site.id),
      "siteName" => site.name,
      "sitename" => site.name,
      "locationId" =>
        site.location && (site.location.legacy_location_id || to_string(site.location_id)),
      "location" => site.location && site.location.name,
      "latitude" =>
        site.legacy_latitude || coordinate(site.location && site.location.coordinates, :lat),
      "longitude" =>
        site.legacy_longitude || coordinate(site.location && site.location.coordinates, :lon),
      "province" => site.legacy_province,
      "countryId" => site.legacy_country_id,
      "regionId" => site.legacy_region_id,
      "municipalityId" => site.legacy_municipality_id,
      "qdgc" => site.qdgc,
      "waterBody" => site.water_body,
      "riverSystem" => site.river_system,
      "contact" => site.contact_text,
      "comments" => site.comments,
      "resolutionStatus" => site.resolution_status,
      "approved" => true
    }
  end

  def hierarchy(assignments) when is_list(assignments) do
    Map.new(assignments, fn %LocationHierarchyAssignment{} = assignment ->
      version = assignment.administrative_unit_version
      unit = version && version.unit

      {assignment.level,
       %{
         "level" => assignment.level,
         "name" => version && version.name,
         "code" => unit && unit.code,
         "validFrom" => format_date(assignment.valid_from),
         "validTo" => format_date(assignment.valid_to),
         "method" => assignment.method,
         "source" => assignment.source
       }}
    end)
  end

  defp surveys(opts) do
    query =
      SiteSurvey
      |> preload(^@survey_preloads)
      |> order_by([survey], desc: survey.surveyed_on, desc: survey.id)

    query =
      case Keyword.get(opts, :approved) do
        approved when is_boolean(approved) -> where(query, [survey], survey.approved == ^approved)
        _ -> query
      end

    query |> Repo.all() |> Enum.map(&site_survey_summary/1)
  end

  defp find_survey(reference) do
    reference = to_string(reference)

    survey =
      case Integer.parse(reference) do
        {id, ""} ->
          case Repo.get(SiteSurvey, id) do
            nil -> Repo.get_by(SiteSurvey, legacy_survey_id: reference)
            survey -> survey
          end

        _ ->
          Repo.get_by(SiteSurvey, legacy_survey_id: reference)
      end

    if survey do
      {:ok, Repo.preload(survey, @survey_preloads)}
    else
      :error
    end
  end

  defp hierarchy_map(nil, _date), do: %{}

  defp hierarchy_map(location_id, date) do
    location_id
    |> Geography.hierarchy_as_of(date)
    |> hierarchy()
  end

  defp site_status(nil), do: "not_recorded"

  defp site_status(%Site{resolution_status: status}) when status in ["pending", "conflict"],
    do: "pending_verification"

  defp site_status(_site), do: "available"

  defp site_fields(nil, _location, _hierarchy), do: nil

  defp site_fields(site, location, hierarchy) do
    %{
      siteName: site.name,
      province: get_in(hierarchy, ["region", "name"]),
      waterBody: nil,
      latitude: coordinate(location && location.coordinates, :lat),
      longitude: coordinate(location && location.coordinates, :lon),
      locationId: location && (location.legacy_location_id || to_string(location.id))
    }
  end

  defp location_fields(nil), do: nil

  defp location_fields(location) do
    %{
      location: location.name,
      locationId: location.legacy_location_id || to_string(location.id),
      latitude: coordinate(location.coordinates, :lat),
      longitude: coordinate(location.coordinates, :lon)
    }
  end

  defp control_agents(survey) do
    survey_agents =
      association(survey, :site_survey_agents)
      |> Enum.map(fn link ->
        %{
          controlAgentId: link.agent && to_string(link.agent.id),
          controlAgent: link.agent && (link.agent.common_name || link.agent.scientific_name)
        }
      end)

    release_agents =
      if survey.site_id do
        AgentRelease
        |> where([release], release.site_id == ^survey.site_id)
        |> preload(:agent)
        |> Repo.all()
        |> Enum.map(fn release ->
          %{
            controlAgentId: release.agent && to_string(release.agent.id),
            controlAgent:
              release.agent && (release.agent.common_name || release.agent.scientific_name)
          }
        end)
      else
        []
      end

    Enum.uniq(survey_agents ++ release_agents)
  end

  defp weed_agent_links(survey) do
    association(survey, :weed_surveys)
    |> Enum.map(fn weed_survey ->
      %{
        weedId: to_string(weed_survey.weed_id),
        weedName:
          weed_survey.weed && (weed_survey.weed.common_name || weed_survey.weed.scientific_name),
        controlAgentId: nil,
        controlAgent: nil
      }
    end)
  end

  defp measurements(survey) do
    association(survey, :weed_surveys)
    |> Enum.flat_map(fn weed_survey ->
      case weed_survey.wh_survey do
        nil ->
          []

        wh_survey ->
          [
            %{
              whmid: to_string(wh_survey.id),
              year: survey.survey_year && to_string(survey.survey_year),
              locality: survey.site && survey.site.name,
              comments: survey.notes,
              averageLongestPetiole: nil,
              averageLeafToPetiole: nil,
              averageMaxRoot: nil,
              averageNumberOfRamets: nil,
              averageNumberOfFlowers: nil,
              averageNumberOfLeaves: nil,
              nEichorniae: nil,
              nBruchi: nil,
              larvae: nil,
              pupae: nil,
              pathogen: nil,
              biomassAbove: nil,
              biomassBelow: nil
            }
          ]
      end
    end)
  end

  defp measurement_readings(survey) do
    association(survey, :weed_surveys)
    |> Enum.flat_map(fn weed_survey ->
      case weed_survey.wh_survey do
        nil ->
          []

        wh_survey ->
          wh_survey.plant_observations
          |> Enum.with_index(1)
          |> Enum.map(fn {observation, index} ->
            %{
              whmid: to_string(wh_survey.id),
              plantNumber: to_string(index),
              longestPetiole: decimal_or_nil(observation.longest_petiole),
              leafToPetiole: decimal_or_nil(observation.leaf2_petiole_length),
              maxRoot: decimal_or_nil(observation.max_root_length),
              ramets: observation.num_ramets && to_string(observation.num_ramets),
              flowers: observation.num_flowers && to_string(observation.num_flowers),
              leaves: observation.num_leaves && to_string(observation.num_leaves)
            }
          end)
      end
    end)
  end

  defp wh_survey(survey) do
    association(survey, :weed_surveys)
    |> Enum.find_value(& &1.wh_survey)
  end

  defp survey_weeds(survey) do
    association(survey, :weed_surveys)
    |> Enum.map(fn weed_survey ->
      weed_survey.weed && (weed_survey.weed.common_name || weed_survey.weed.scientific_name)
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp weed_kind(survey) do
    case association(survey, :weed_surveys) do
      [weed_survey | _] -> weed_survey.kind
      _ -> nil
    end
  end

  defp percent_cover(survey) do
    association(survey, :coverage_estimates)
    |> Enum.find_value(fn estimate -> decimal_or_nil(estimate.percentage_cover) end)
  end

  defp percent_damage(survey) do
    association(survey, :weed_surveys)
    |> Enum.find_value(fn weed_survey ->
      subtype =
        weed_survey.water_lettuce_survey || weed_survey.azolla_survey ||
          weed_survey.salvinia_survey || weed_survey.parrots_feather_survey

      subtype && decimal_or_nil(subtype.percent_damaged)
    end)
  end

  defp attachment_ids(attachments, kind) do
    attachments
    |> Enum.filter(&(&1.kind == kind))
    |> Enum.map(&to_string(&1.stored_file_id))
  end

  defp attachment_links(attachments, kind, prefix) do
    attachments
    |> Enum.filter(&(&1.kind == kind))
    |> Enum.map(fn attachment ->
      id = to_string(attachment.stored_file_id)
      %{id: id, url: prefix <> id}
    end)
  end

  defp implementer(implementer) do
    %{
      "_id" => to_string(implementer.id),
      "id" => to_string(implementer.id),
      "implementerId" => to_string(implementer.id),
      "firstname" => implementer.first_name,
      "surname" => implementer.last_name,
      "fsname" =>
        [implementer.first_name, implementer.last_name]
        |> Enum.reject(&is_nil/1)
        |> Enum.join(" "),
      "organisation" => implementer.organisation,
      "email" => implementer.email,
      "approved" => true
    }
  end

  defp weed(weed) do
    %{
      "_id" => to_string(weed.id),
      "id" => to_string(weed.id),
      "weedId" => to_string(weed.id),
      "weedname" => weed.common_name || weed.scientific_name,
      "weedName" => weed.common_name || weed.scientific_name,
      "commonName" => weed.common_name,
      "scientificName" => weed.scientific_name,
      "approved" => true
    }
  end

  defp agent(agent) do
    %{
      "_id" => to_string(agent.id),
      "id" => to_string(agent.id),
      "controlAgentId" => agent_code(agent),
      "code" => agent.code || agent_code(agent),
      "controlAgent" => agent.common_name || agent.scientific_name,
      "commonName" => agent.common_name,
      "scientificName" => agent.scientific_name,
      "approved" => true
    }
  end

  defp programs(kind) do
    Program
    |> where([program], program.kind == ^kind)
    |> Repo.all()
    |> Enum.map(fn program ->
      %{
        "_id" => to_string(program.id),
        "id" => to_string(program.id),
        "#{kind}Id" => program.code || to_string(program.id),
        "#{kind}" => program.name,
        "name" => program.name,
        "description" => program.description,
        "approved" => true
      }
    end)
  end

  defp units(level) do
    AdministrativeUnit
    |> where([unit], unit.level == ^level)
    |> order_by([unit], asc: unit.current_name)
    |> Repo.all()
    |> Enum.map(&unit_document(&1, level))
  end

  defp unit_document(%AdministrativeUnit{} = unit, level) do
    base = %{
      "_id" => to_string(unit.id),
      "id" => to_string(unit.id),
      "#{level}Id" => unit.code || to_string(unit.id),
      "#{level}" => unit.current_name,
      "dataSourceId" => "",
      "dataStatusId" => "",
      "dataAccessId" => "",
      "userLogin" => nil,
      "approved" => true
    }

    case level do
      "country" -> Map.put(base, "continentId", parent_code(unit, "continent") || "")
      "region" -> Map.put(base, "countryId", parent_code(unit, "country") || "")
      "district" -> Map.put(base, "regionId", parent_code(unit, "region") || "")
      _ -> base
    end
  end

  defp parent_code(unit, level) do
    AdministrativeUnitVersion
    |> where([version], version.unit_id == ^unit.id)
    |> order_by([version], desc: version.valid_from)
    |> limit(1)
    |> preload(parent_unit_version: :unit)
    |> Repo.one()
    |> case do
      %{parent_unit_version: %{unit: %{level: ^level, code: code}}} -> code
      _ -> nil
    end
  end

  defp survey_weed_agents do
    WeedSurvey
    |> preload([:site_survey, :weed, weed_survey_agents: :agent])
    |> Repo.all()
    |> Enum.flat_map(fn weed_survey ->
      case association(weed_survey, :weed_survey_agents) do
        [] ->
          [survey_weed_agent(weed_survey, nil)]

        links ->
          Enum.map(links, &survey_weed_agent(weed_survey, &1))
      end
    end)
  end

  defp survey_weed_agent(weed_survey, nil) do
    %{
      "_id" => to_string(weed_survey.id),
      "id" => to_string(weed_survey.id),
      "swaid" => to_string(weed_survey.id),
      "surveyId" =>
        weed_survey.site_survey.legacy_survey_id || to_string(weed_survey.site_survey_id),
      "weedId" => to_string(weed_survey.weed_id),
      "controlAgentId" => nil,
      "approved" => true
    }
  end

  defp survey_weed_agent(weed_survey, link) do
    legacy_id = link.legacy_swaid || link.id

    %{
      "_id" => to_string(legacy_id),
      "id" => to_string(legacy_id),
      "swaid" => to_string(legacy_id),
      "surveyId" =>
        weed_survey.site_survey.legacy_survey_id || to_string(weed_survey.site_survey_id),
      "weedId" => to_string(weed_survey.weed_id),
      "controlAgentId" => agent_code(link.agent),
      "approved" => true
    }
  end

  defp survey_control_agents do
    SiteSurveyAgent
    |> preload([:site_survey, :agent])
    |> Repo.all()
    |> Enum.map(fn link ->
      legacy_id = link.legacy_link_id || link.id

      %{
        "_id" => to_string(legacy_id),
        "id" => to_string(legacy_id),
        "surveyId" => link.site_survey.legacy_survey_id || to_string(link.site_survey_id),
        "controlAgentId" => agent_code(link.agent),
        "kind" => link.kind,
        "approved" => true
      }
    end)
  end

  defp site_inspections do
    SiteInspection
    |> preload([:site, site_inspection_weeds: :weed])
    |> Repo.all()
    |> Enum.map(&site_inspection/1)
  end

  defp site_inspection(%SiteInspection{} = inspection) do
    observations = association(inspection, :site_inspection_weeds)

    %{
      "_id" => to_string(inspection.id),
      "id" => to_string(inspection.id),
      "siteInspectionId" => inspection.legacy_inspection_id || to_string(inspection.id),
      "siteId" =>
        (inspection.site && inspection.site.legacy_site_id) ||
          inspection.legacy_site_id ||
          to_string(inspection.site_id),
      "inspectionDate" => format_date(inspection.inspected_on),
      "comments" => inspection.comments,
      "wh" => weed_present?(observations, 2),
      "azolla" => weed_present?(observations, 1),
      "salvinia" => weed_present?(observations, 7),
      "parrotSFeather" => weed_present?(observations, 8),
      "waterLettuce" => weed_present?(observations, 10),
      "approved" => true
    }
  end

  defp site_inspection_weeds do
    SiteInspectionWeed
    |> preload([:site_inspection, :weed])
    |> Repo.all()
    |> Enum.map(fn observation ->
      %{
        "_id" => to_string(observation.id),
        "id" => to_string(observation.id),
        "siteInspectionWeedId" =>
          observation.legacy_inspection_weed_id || to_string(observation.id),
        "siteInspectionId" =>
          observation.site_inspection.legacy_inspection_id ||
            to_string(observation.site_inspection_id),
        "weedId" => to_string(observation.weed_id),
        "status" => observation.status == "present",
        "description" => observation.notes,
        "approved" => true
      }
    end)
  end

  defp weed_present?(observations, weed_id) do
    Enum.any?(observations, fn observation ->
      observation.weed_id == weed_id and observation.status == "present"
    end)
  end

  defp agent_code(%Agent{} = agent) do
    cond do
      is_integer(agent.legacy_control_agent_id) ->
        to_string(agent.legacy_control_agent_id)

      is_binary(agent.code) and String.trim(agent.code) != "" ->
        agent.code

      true ->
        to_string(agent.id)
    end
  end

  defp agent_code(_agent), do: nil

  defp coordinate(nil, _axis), do: nil
  defp coordinate(%Geo.Point{coordinates: {lon, _lat}}, :lon), do: lon
  defp coordinate(%Geo.Point{coordinates: {_lon, lat}}, :lat), do: lat
  defp coordinate(_geometry, _axis), do: nil

  defp format_date(nil), do: nil
  defp format_date(%Date{} = date), do: Date.to_iso8601(date)

  defp format_datetime(nil), do: nil

  defp format_datetime(%DateTime{} = datetime),
    do: datetime |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp format_point(nil), do: nil
  defp format_point(%Geo.Point{coordinates: {lon, lat}}), do: "#{lat}, #{lon}"
  defp format_point(other), do: other

  defp decimal_or_nil(nil), do: nil
  defp decimal_or_nil(%Decimal{} = value), do: Decimal.to_string(value)

  defp searchable(nil), do: ""
  defp searchable(value) when is_binary(value), do: value
  defp searchable(value) when is_number(value), do: to_string(value)
  defp searchable(value) when is_atom(value), do: to_string(value)
  defp searchable(value), do: inspect(value)

  defp association(struct, field) do
    case Map.get(struct, field) do
      %Ecto.Association.NotLoaded{} -> []
      nil -> []
      values when is_list(values) -> values
      value -> value
    end
  end

  defp association_one(struct, field) do
    case Map.get(struct, field) do
      %Ecto.Association.NotLoaded{} -> nil
      value -> value
    end
  end
end
