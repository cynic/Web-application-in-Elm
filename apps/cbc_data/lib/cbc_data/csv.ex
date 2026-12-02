defmodule CbcData.CSV do
  @moduledoc """
  Idempotent CSV imports into the normalized SQL schema.

  The controller normalizes CSV headers to camelCase and validates the
  identity fields before calling this module. Imported rows are audited with
  `source: "import"`.
  """

  import Ecto.Query

  alias CbcData.Audit
  alias CbcData.Geography
  alias CbcData.ReferenceData.{Agent, Implementer, Location, Site, Weed}
  alias CbcData.Repo
  alias CbcData.Surveys

  alias CbcData.Surveys.{
    SiteInspection,
    SiteInspectionWeed,
    SiteSurvey,
    SiteSurveyAgent,
    WeedSurvey,
    WeedSurveyAgent
  }

  @supported ~w(
    WeedNames ControlAgents Implementers Locations Sites Surveys
    SurveyWeedAgent SurveyControlAgents SiteInspections SiteInspectionWeeds
  )

  def supported, do: @supported
  def supported?(collection), do: collection in @supported

  def import(collection, rows, audit \\ %{}) do
    if supported?(collection) do
      audit = audit |> Map.put_new(:source, "import")

      Repo.transaction(
        fn ->
          rows
          |> Enum.with_index(2)
          |> Enum.reduce(%{inserted: 0, updated: 0, unchanged: 0}, fn {row, row_number}, counts ->
            case import_row(collection, row, audit) do
              {:ok, outcome} ->
                Map.update!(counts, outcome, &(&1 + 1))

              {:error, reason} ->
                Repo.rollback({:row_error, row_number, reason})
            end
          end)
        end,
        timeout: :infinity
      )
    else
      {:error, {:unsupported_collection, collection}}
    end
  end

  defp import_row("WeedNames", row, audit), do: import_weed(row, audit)
  defp import_row("ControlAgents", row, audit), do: import_agent(row, audit)
  defp import_row("Implementers", row, audit), do: import_implementer(row, audit)
  defp import_row("Locations", row, audit), do: import_location(row, audit)
  defp import_row("Sites", row, audit), do: import_site(row, audit)
  defp import_row("Surveys", row, audit), do: import_survey(row, audit)
  defp import_row("SurveyWeedAgent", row, audit), do: import_survey_weed_agent(row, audit)
  defp import_row("SurveyControlAgents", row, audit), do: import_survey_control_agent(row, audit)
  defp import_row("SiteInspections", row, audit), do: import_site_inspection(row, audit)
  defp import_row("SiteInspectionWeeds", row, audit), do: import_site_inspection_weed(row, audit)

  defp import_weed(row, audit) do
    with {:ok, legacy_id} <- required_integer(row, "weedId"),
         weed_name when is_binary(weed_name) <-
           required_string(row, ["weedname", "weedName", "name"]) do
      upsert(
        Weed,
        :legacy_weed_id,
        legacy_id,
        %{common_name: weed_name, legacy_weed_id: legacy_id},
        audit,
        "weed"
      )
    else
      nil -> {:error, :missing_weed_name}
      {:error, reason} -> {:error, reason}
    end
  end

  defp import_agent(row, audit) do
    with {:ok, legacy_id} <- required_integer(row, "controlAgentId"),
         name when is_binary(name) <- required_string(row, ["controlAgent", "name"]) do
      upsert(
        Agent,
        :legacy_control_agent_id,
        legacy_id,
        %{
          common_name: name,
          code: Integer.to_string(legacy_id),
          legacy_control_agent_id: legacy_id
        },
        audit,
        "agent"
      )
    else
      nil -> {:error, :missing_agent_name}
      {:error, reason} -> {:error, reason}
    end
  end

  defp import_implementer(row, audit) do
    with {:ok, legacy_id} <- required_integer(row, "implementerId") do
      attrs = %{
        first_name: blank(row_value(row, "firstName")),
        last_name: blank(row_value(row, "surname")),
        organisation: blank(row_value(row, "organisation")),
        office_phone: blank(row_value(row, "officePhone")),
        email: blank(row_value(row, "email")),
        address: blank(row_value(row, "postalAddress")),
        legacy_implementer_id: legacy_id
      }

      upsert(Implementer, :legacy_implementer_id, legacy_id, attrs, audit, "implementer")
    end
  end

  defp import_location(row, audit) do
    with legacy_id when is_binary(legacy_id) <- required_string(row, ["locationId"]),
         name when is_binary(name) <-
           required_string(row, ["location", "locationName", "siteName"]) do
      attrs =
        %{
          name: name,
          legacy_location_id: legacy_id,
          latitude_width: parse_float(row_value(row, "latitudeWidth")),
          longitude_width: parse_float(row_value(row, "longitudeWidth")),
          altitude: parse_float(row_value(row, "altitude")),
          amplitude: parse_float(row_value(row, "amplitude")),
          map_name: blank(row_value(row, "mapName")),
          map_zoom: parse_integer(row_value(row, "mapZoom")),
          qdgc: blank(row_value(row, "qdgc")),
          coordinates: point_from(row)
        }
        |> compact()

      upsert(Location, :legacy_location_id, legacy_id, attrs, audit, "location")
    else
      nil -> {:error, :missing_location_name}
      _ -> {:error, :missing_identifier}
    end
  end

  defp import_site(row, audit) do
    with legacy_id when is_binary(legacy_id) <- required_string(row, ["siteId"]),
         site_name when is_binary(site_name) <-
           required_string(row, ["siteName", "sitename", "name"]),
         {:ok, location} <- resolve_location(row, audit) do
      attrs =
        %{
          name: site_name,
          legacy_site_id: legacy_id,
          location_id: location.id,
          coordinates: point_from(row),
          water_body: blank(row_value(row, "waterBody")),
          river_system: blank(row_value(row, "riverSystem")),
          legacy_province: blank(row_value(row, "province")),
          legacy_country_id: blank(row_value(row, "countryId")),
          legacy_region_id: blank(row_value(row, "regionId")),
          legacy_municipality_id: blank(row_value(row, "municipalityId")),
          qdgc: blank(row_value(row, "qdgc")),
          contact_text: blank(row_value(row, "contact")),
          comments: blank(row_value(row, "comments")),
          resolution_status: "verified"
        }
        |> compact()

      upsert(Site, :legacy_site_id, legacy_id, attrs, audit, "site")
    else
      nil -> {:error, :missing_site_name}
      {:error, reason} -> {:error, reason}
    end
  end

  defp import_survey(row, audit) do
    with legacy_id when is_binary(legacy_id) <- required_string(row, ["surveyId"]),
         {:ok, site} <- resolve_site(row, audit),
         {:ok, date, year, precision} <- survey_date(row) do
      attrs = %{
        location_id: site.location_id,
        site_id: site.id,
        legacy_site_id: site.legacy_site_id,
        surveyed_on: date,
        survey_year: year,
        date_precision: precision,
        survey_type: blank(row_value(row, "surveyType")),
        notes: blank(row_value(row, "remarks")) || blank(row_value(row, "notes")),
        weather: blank(row_value(row, "weather")),
        data_capturer: blank(row_value(row, "dataCapturer")) || blank(row_value(row, "assessor")),
        legacy_survey_id: legacy_id,
        source: "import"
      }

      upsert(SiteSurvey, :legacy_survey_id, legacy_id, attrs, audit, "site_survey")
    end
  end

  defp import_survey_weed_agent(row, audit) do
    with {:ok, swaid} <- required_integer(row, "swaid"),
         {:ok, survey} <- find_survey(row_value(row, "surveyId")),
         {:ok, weed} <- find_weed(row_value(row, "weedId")),
         {:ok, kind} <- Surveys.weed_kind_for(weed.id) do
      weed_survey =
        case Repo.get_by(WeedSurvey, site_survey_id: survey.id, weed_id: weed.id) do
          nil ->
            {:ok, weed_survey} =
              Surveys.create_weed_survey(
                %{site_survey_id: survey.id, weed_id: weed.id, kind: kind},
                audit
              )

            weed_survey

          existing ->
            existing
        end

      case blank(row_value(row, "controlAgentId")) do
        nil ->
          {:ok, :unchanged}

        agent_value ->
          with {:ok, agent} <- find_agent(agent_value) do
            upsert(
              WeedSurveyAgent,
              :legacy_swaid,
              swaid,
              %{
                weed_survey_id: weed_survey.id,
                agent_id: agent.id,
                legacy_swaid: swaid
              },
              audit,
              "weed_survey_agent"
            )
          end
      end
    end
  end

  defp import_survey_control_agent(row, audit) do
    with {:ok, link_id} <- required_integer(row, "id"),
         {:ok, survey} <- find_survey(row_value(row, "surveyId")),
         {:ok, agent} <- find_agent(row_value(row, "controlAgentId")) do
      upsert(
        SiteSurveyAgent,
        :legacy_link_id,
        link_id,
        %{
          site_survey_id: survey.id,
          agent_id: agent.id,
          kind: "control",
          legacy_link_id: link_id
        },
        audit,
        "site_survey_agent"
      )
    end
  end

  defp import_site_inspection(row, audit) do
    with {:ok, legacy_id} <- required_integer(row, "siteInspectionId"),
         {:ok, site} <- resolve_site(row, audit) do
      attrs = %{
        site_id: site.id,
        legacy_site_id: site.legacy_site_id,
        legacy_inspection_id: Integer.to_string(legacy_id),
        inspected_on: parse_date(row_value(row, "inspectionDate")),
        comments: blank(row_value(row, "comments"))
      }

      upsert(
        SiteInspection,
        :legacy_inspection_id,
        Integer.to_string(legacy_id),
        attrs,
        audit,
        "site_inspection"
      )
    end
  end

  defp import_site_inspection_weed(row, audit) do
    with {:ok, legacy_id} <- required_integer(row, "siteInspectionWeedId"),
         {:ok, inspection} <- find_inspection(row_value(row, "siteInspectionId")),
         {:ok, weed} <- find_weed(row_value(row, "weedId")) do
      status =
        case row_value(row, "status") do
          true -> "present"
          "true" -> "present"
          false -> "absent"
          "false" -> "absent"
          _ -> "not_recorded"
        end

      attrs = %{
        site_inspection_id: inspection.id,
        weed_id: weed.id,
        status: status,
        notes: blank(row_value(row, "description")),
        legacy_inspection_weed_id: legacy_id
      }

      upsert(
        SiteInspectionWeed,
        :legacy_inspection_weed_id,
        legacy_id,
        attrs,
        audit,
        "site_inspection_weed"
      )
    end
  end

  defp resolve_site(row, audit) do
    legacy_id = blank(row_value(row, "siteId"))

    case legacy_id do
      nil ->
        with {:ok, location} <- resolve_location(row, audit) do
          create_site_from_row(row, location, audit)
        end

      id ->
        case find_unique(Site, :legacy_site_id, id) do
          {:one, site} ->
            {:ok, site}

          {:many, _} ->
            {:error, {:duplicate_identity, :legacy_site_id, id}}

          :none ->
            with {:ok, location} <- resolve_location(row, audit) do
              create_site_from_row(row, location, audit)
            end
        end
    end
  end

  defp create_site_from_row(row, location, audit) do
    name =
      blank(row_value(row, "siteName")) ||
        blank(row_value(row, "sitename")) ||
        blank(row_value(row, "location")) ||
        blank(row_value(row, "locationName"))

    if name do
      attrs =
        %{
          name: name,
          location_id: location.id,
          legacy_site_id: blank(row_value(row, "siteId")),
          coordinates: point_from(row),
          water_body: blank(row_value(row, "waterBody")),
          river_system: blank(row_value(row, "riverSystem")),
          legacy_province: blank(row_value(row, "province")),
          legacy_country_id: blank(row_value(row, "countryId")),
          legacy_region_id: blank(row_value(row, "regionId")),
          legacy_municipality_id: blank(row_value(row, "municipalityId")),
          qdgc: blank(row_value(row, "qdgc")),
          contact_text: blank(row_value(row, "contact")),
          comments: blank(row_value(row, "comments")),
          resolution_status: "pending"
        }
        |> compact()

      Geography.create_site(attrs, audit)
    else
      {:error, :missing_site_name}
    end
  end

  defp resolve_location(row, audit) do
    legacy_id = blank(row_value(row, "locationId"))

    name =
      blank(row_value(row, "location")) ||
        blank(row_value(row, "locationName")) ||
        blank(row_value(row, "siteName")) ||
        blank(row_value(row, "sitename"))

    case legacy_id do
      nil ->
        find_or_create_location_by_name(name, row, audit)

      id ->
        case find_unique(Location, :legacy_location_id, id) do
          :none ->
            if name do
              Geography.create_location(
                %{
                  name: name,
                  legacy_location_id: id,
                  coordinates: point_from(row)
                }
                |> compact(),
                audit
              )
            else
              {:error, :missing_location_name}
            end

          {:one, location} ->
            {:ok, location}

          {:many, _} ->
            {:error, {:duplicate_identity, :legacy_location_id, id}}
        end
    end
  end

  defp find_or_create_location_by_name(nil, _row, _audit), do: {:error, :missing_location}

  defp find_or_create_location_by_name(name, row, audit) do
    case Repo.get_by(Location, name: name) do
      nil ->
        Geography.create_location(
          %{name: name, coordinates: point_from(row)} |> compact(),
          audit
        )

      location ->
        {:ok, location}
    end
  end

  defp survey_date(row) do
    case blank(row_value(row, "date")) do
      nil ->
        case parse_integer(row_value(row, "year")) do
          nil ->
            {:error, :missing_year}

          year ->
            case Date.new(year, 1, 1) do
              {:ok, date} -> {:ok, date, year, "year"}
              _ -> {:error, :invalid_year}
            end
        end

      date_value ->
        case parse_date(date_value) do
          nil -> {:error, :invalid_date}
          date -> {:ok, date, date.year, "exact"}
        end
    end
  end

  defp find_survey(value) do
    case blank(value) do
      nil ->
        {:error, :missing_survey}

      id ->
        case find_unique(SiteSurvey, :legacy_survey_id, id) do
          {:one, survey} -> {:ok, survey}
          :none -> {:error, :unknown_survey}
          {:many, _} -> {:error, {:duplicate_identity, :legacy_survey_id, id}}
        end
    end
  end

  defp find_weed(value) do
    with id when not is_nil(id) <- parse_integer(value) do
      case Repo.get_by(Weed, legacy_weed_id: id) do
        nil -> {:error, :unknown_weed}
        weed -> {:ok, weed}
      end
    else
      _ -> {:error, :missing_weed}
    end
  end

  defp find_agent(value) do
    with id when not is_nil(id) <- parse_integer(value) do
      case Repo.get_by(Agent, legacy_control_agent_id: id) do
        nil -> {:error, :unknown_agent}
        agent -> {:ok, agent}
      end
    else
      _ -> {:error, :missing_agent}
    end
  end

  defp find_inspection(value) do
    with id when not is_nil(id) <- parse_integer(value) do
      case Repo.get_by(SiteInspection, legacy_inspection_id: Integer.to_string(id)) do
        nil -> {:error, :unknown_site_inspection}
        inspection -> {:ok, inspection}
      end
    else
      _ -> {:error, :missing_site_inspection}
    end
  end

  defp upsert(schema, field, value, attrs, audit, entity_type) do
    case find_unique(schema, field, value) do
      :none ->
        case Repo.insert(schema.changeset(struct(schema), attrs)) do
          {:ok, entity} ->
            audit_entity(entity, audit, "insert", entity_type)
            {:ok, :inserted}

          {:error, changeset} ->
            {:error, changeset}
        end

      {:one, existing} ->
        changeset = schema.changeset(existing, attrs)

        if changeset.changes == %{} do
          {:ok, :unchanged}
        else
          case Repo.update(changeset) do
            {:ok, entity} ->
              audit_entity(entity, audit, "update", entity_type)
              {:ok, :updated}

            {:error, changeset} ->
              {:error, changeset}
          end
        end

      {:many, _} ->
        {:error, {:duplicate_identity, field, value}}
    end
  end

  defp find_unique(schema, field, value) do
    case Repo.all(from(entity in schema, where: field(entity, ^field) == ^value)) do
      [] -> :none
      [entity] -> {:one, entity}
      many -> {:many, many}
    end
  end

  defp audit_entity(entity, audit, action, entity_type) do
    Audit.record(
      audit
      |> Map.put(:action, action)
      |> Map.put(:entity_type, entity_type)
      |> Map.put(:entity_id, to_string(entity.id))
    )
  end

  defp row_value(row, key) when is_map(row), do: Map.get(row, key)
  defp row_value(_row, _key), do: nil

  defp required_string(row, keys) do
    Enum.find_value(keys, fn key ->
      case blank(row_value(row, key)) do
        nil -> nil
        value -> value
      end
    end)
  end

  defp required_integer(row, key) do
    case parse_integer(row_value(row, key)) do
      nil -> {:error, :missing_identifier}
      value -> {:ok, value}
    end
  end

  defp parse_integer(value) when is_integer(value), do: value
  defp parse_integer(value) when is_float(value) and value == trunc(value), do: trunc(value)

  defp parse_integer(value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {integer, ""} -> integer
      _ -> nil
    end
  end

  defp parse_integer(_value), do: nil

  defp parse_float(value) when is_float(value), do: value
  defp parse_float(value) when is_integer(value), do: value * 1.0

  defp parse_float(value) when is_binary(value) do
    case Float.parse(String.trim(value)) do
      {number, ""} -> number
      _ -> nil
    end
  end

  defp parse_float(_value), do: nil

  defp parse_date(nil), do: nil

  defp parse_date(%Date{} = date), do: date

  defp parse_date(value) when is_binary(value) do
    value = String.trim(value)

    case Date.from_iso8601(value) do
      {:ok, date} ->
        date

      _ ->
        case Regex.run(~r/^(\d{1,2})\/(\d{1,2})\/(\d{4})$/, value) do
          [_, month, day, year] ->
            with {month, ""} <- Integer.parse(month),
                 {day, ""} <- Integer.parse(day),
                 {year, ""} <- Integer.parse(year),
                 {:ok, date} <- Date.new(year, month, day) do
              date
            else
              _ -> nil
            end

          _ ->
            nil
        end
    end
  end

  defp parse_date(_value), do: nil

  defp point_from(row) do
    latitude = parse_float(row_value(row, "latitude"))
    longitude = parse_float(row_value(row, "longitude"))

    if is_float(latitude) and is_float(longitude) and
         latitude >= -90 and latitude <= 90 and longitude >= -180 and longitude <= 180 do
      %Geo.Point{coordinates: {longitude, latitude}, srid: 4326}
    else
      nil
    end
  end

  defp blank(nil), do: nil

  defp blank(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp blank(value), do: value

  defp compact(map) do
    Map.reject(map, fn {_key, value} -> is_nil(value) end)
  end
end
