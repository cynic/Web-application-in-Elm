defmodule CbcData.Surveys do
  @moduledoc """
  Survey write/read entry points.

  Writes go through `Ecto.Multi` and are recorded in the audit trail.
  """

  import Ecto.Query

  alias CbcData.Audit
  alias CbcData.Files
  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.{Agent, Location, Site, Weed}
  alias CbcData.Repo
  alias CbcData.Surveys.CoverageEstimate
  alias CbcData.Surveys.AgentRelease
  alias CbcData.Surveys.OtherWeedPresent
  alias CbcData.Surveys.SiteInspection
  alias CbcData.Surveys.SiteInspectionWeed
  alias CbcData.Surveys.SiteSurvey
  alias CbcData.Surveys.SiteSurveyAgent
  alias CbcData.Surveys.WeedSurvey
  alias CbcData.Surveys.WeedSurveyAgent
  alias CbcData.Surveys.WhAgentSurvey
  alias CbcData.Surveys.WhQuadratObservation
  alias CbcData.Surveys.WhSurvey
  alias CbcData.Surveys.PlantObservation
  alias CbcData.Surveys.WeevilObservation
  alias CbcData.Surveys.MothObservation
  alias CbcData.Surveys.MiteObservation
  alias CbcData.Surveys.MiridObservation
  alias CbcData.Surveys.PathogenObservation

  def list_site_surveys do
    SiteSurvey
    |> preload([
      :location,
      :site,
      :surveyor,
      :attachments,
      :weed_surveys,
      site_survey_agents: :agent
    ])
    |> order_by([s], desc: s.surveyed_on, desc: s.id)
    |> Repo.all()
  end

  def get_site_survey!(id) do
    SiteSurvey
    |> preload([
      :location,
      :site,
      :surveyor,
      :site_survey_programs,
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
    ])
    |> Repo.get!(id)
  end

  def get_site_inspection!(id) do
    SiteInspection
    |> preload([:site, :attachments, site_inspection_weeds: :weed])
    |> Repo.get!(id)
  end

  def list_site_inspections do
    SiteInspection
    |> preload([:site, :attachments, :site_inspection_weeds])
    |> order_by([i], desc: i.inspected_on, desc: i.id)
    |> Repo.all()
  end

  @doc """
  Creates a normalized survey from the existing upload-form parameters.

  The form is still legacy-shaped. This adapter resolves or creates the stable
  location/site, records hierarchy hints, creates weed links, and attaches
  already-stored files.
  """
  def create_from_legacy_params(params, attachments \\ [], audit \\ %{}) do
    params = Map.new(params)
    site_name = present_string(params["site"]) || "Unknown site"

    actor =
      present_string(params["created_by"]) ||
        present_string(Map.get(audit, :actor_email)) ||
        present_string(Map.get(audit, "actor_email"))

    with {:ok, surveyed_on} <- parse_date(params["date"]),
         {:ok, point} <- parse_point(params["geospatialCoordinates"]),
         {:ok, location} <- resolve_location(site_name, point, audit),
         {:ok, site} <- resolve_site(location, site_name, audit),
         {:ok, survey} <-
           create_site_survey(
             %{
               location_id: location.id,
               site_id: site.id,
               surveyed_on: surveyed_on,
               survey_year: surveyed_on.year,
               date_precision: "exact",
               survey_type: present_string(params["surveyType"]),
               notes: present_string(params["notes"]),
               weather: present_string(params["weather"]),
               legacy_survey_id: present_string(params["surveyId"]),
               data_capturer: present_string(params["dataCapturer"]) || actor,
               approved: false,
               created_by: actor,
               updated_by: actor,
               source: "web"
             },
             audit
           ),
         :ok <- attach_files(survey, attachments, audit),
         :ok <- add_hierarchy(location, surveyed_on, params, audit),
         :ok <- add_weed_surveys(survey, params, audit),
         :ok <- add_other_weeds(survey, params, audit),
         :ok <- add_control_agent(survey, params, audit) do
      {:ok, survey}
    end
  end

  def create_site_survey(attrs, audit \\ %{}) do
    insert_one(
      :site_survey,
      SiteSurvey.changeset(%SiteSurvey{}, attrs),
      audit,
      "site_survey"
    )
  end

  def create_weed_survey(attrs, audit \\ %{}) do
    insert_one(
      :weed_survey,
      WeedSurvey.changeset(%WeedSurvey{}, attrs),
      audit,
      "weed_survey"
    )
  end

  def create_site_inspection(attrs, audit \\ %{}) do
    insert_one(
      :site_inspection,
      SiteInspection.changeset(%SiteInspection{}, attrs),
      audit,
      "site_inspection"
    )
  end

  def create_site_inspection_weed(attrs, audit \\ %{}) do
    insert_one(
      :site_inspection_weed,
      SiteInspectionWeed.changeset(%SiteInspectionWeed{}, attrs),
      audit,
      "site_inspection_weed"
    )
  end

  def create_weed_survey_agent(attrs, audit \\ %{}) do
    insert_one(
      :weed_survey_agent,
      WeedSurveyAgent.changeset(%WeedSurveyAgent{}, attrs),
      audit,
      "weed_survey_agent"
    )
  end

  def create_agent_release(attrs, audit \\ %{}) do
    insert_one(
      :agent_release,
      AgentRelease.changeset(%AgentRelease{}, attrs),
      audit,
      "agent_release"
    )
  end

  @doc """
  Creates a site inspection and its explicit weed observations atomically.
  """
  def create_site_inspection_bundle(attrs, observations, audit \\ %{}) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(
        :site_inspection,
        SiteInspection.changeset(%SiteInspection{}, attrs)
      )
      |> Audit.multi(:site_inspection, audit_attrs(audit, "insert", "site_inspection"))

    multi =
      observations
      |> Enum.with_index()
      |> Enum.reduce(multi, fn {observation, index}, multi ->
        key = :"site_inspection_weed_#{index}"

        multi
        |> Ecto.Multi.insert(key, fn %{site_inspection: inspection} ->
          observation
          |> Map.put(:site_inspection_id, inspection.id)
          |> then(&SiteInspectionWeed.changeset(%SiteInspectionWeed{}, &1))
        end)
        |> Audit.multi(key, audit_attrs(audit, "insert", "site_inspection_weed"))
      end)

    case Repo.transaction(multi) do
      {:ok, %{site_inspection: inspection}} -> {:ok, inspection}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  @doc """
  Creates a survey, its weed rows, coverage estimates, and per-weed agent links.

  Rows must be normalized maps with `:weed_id`, `:kind`, and optional
  `:percentage_cover`, `:raw_value`, `:agent_id`, and `:notes`.
  """
  def create_survey_bundle(attrs, rows, audit \\ %{}, survey_agent_ids \\ []) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:site_survey, SiteSurvey.changeset(%SiteSurvey{}, attrs))
      |> Audit.multi(:site_survey, audit_attrs(audit, "insert", "site_survey"))

    multi =
      rows
      |> Enum.with_index()
      |> Enum.reduce(multi, fn {row, index}, multi ->
        add_survey_row(multi, row, index, audit)
      end)

    multi =
      survey_agent_ids
      |> Enum.uniq()
      |> Enum.with_index()
      |> Enum.reduce(multi, fn {agent_id, index}, multi ->
        key = :"site_survey_agent_#{index}"

        multi
        |> Ecto.Multi.insert(key, fn %{site_survey: survey} ->
          SiteSurveyAgent.changeset(%SiteSurveyAgent{}, %{
            site_survey_id: survey.id,
            agent_id: agent_id,
            kind: "control"
          })
        end)
        |> Audit.multi(key, audit_attrs(audit, "insert", "site_survey_agent"))
      end)

    case Repo.transaction(multi) do
      {:ok, %{site_survey: survey}} -> {:ok, survey}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def weed_kind_for(weed_id) when is_integer(weed_id) do
    case Repo.get(Weed, weed_id) do
      nil ->
        {:error, :unknown_weed}

      weed ->
        {:ok, infer_kind(weed.common_name || weed.scientific_name)}
    end
  end

  def weed_kind_for(_weed_id), do: {:error, :unknown_weed}

  @doc """
  Creates a water-hyacinth survey with quadrats, plant readings, and agent
  observations atomically.
  """
  def create_water_hyacinth_bundle(
        attrs,
        weed_id,
        wh_attrs,
        quadrats,
        plants,
        agent_survey_attrs,
        observations,
        audit \\ %{}
      ) do
    multi =
      Ecto.Multi.new()
      |> Ecto.Multi.insert(:site_survey, SiteSurvey.changeset(%SiteSurvey{}, attrs))
      |> Audit.multi(:site_survey, audit_attrs(audit, "insert", "site_survey"))
      |> Ecto.Multi.insert(:weed_survey, fn %{site_survey: survey} ->
        WeedSurvey.changeset(%WeedSurvey{}, %{
          site_survey_id: survey.id,
          weed_id: weed_id,
          kind: "water_hyacinth"
        })
      end)
      |> Audit.multi(:weed_survey, audit_attrs(audit, "insert", "weed_survey"))
      |> Ecto.Multi.insert(:wh_survey, fn %{weed_survey: weed_survey} ->
        wh_attrs
        |> Map.put(:weed_survey_id, weed_survey.id)
        |> then(&WhSurvey.changeset(%WhSurvey{}, &1))
      end)
      |> Audit.multi(:wh_survey, audit_attrs(audit, "insert", "wh_survey"))

    multi =
      quadrats
      |> Enum.with_index()
      |> Enum.reduce(multi, fn {attrs, index}, multi ->
        key = :"wh_quadrat_#{index}"

        multi
        |> Ecto.Multi.insert(key, fn %{wh_survey: wh_survey} ->
          attrs
          |> Map.put(:wh_survey_id, wh_survey.id)
          |> then(&WhQuadratObservation.changeset(%WhQuadratObservation{}, &1))
        end)
        |> Audit.multi(key, audit_attrs(audit, "insert", "wh_quadrat_observation"))
      end)

    multi =
      plants
      |> Enum.with_index()
      |> Enum.reduce(multi, fn {attrs, index}, multi ->
        key = :"plant_observation_#{index}"

        multi
        |> Ecto.Multi.insert(key, fn %{wh_survey: wh_survey} ->
          attrs
          |> Map.put(:wh_survey_id, wh_survey.id)
          |> then(&PlantObservation.changeset(%PlantObservation{}, &1))
        end)
        |> Audit.multi(key, audit_attrs(audit, "insert", "plant_observation"))
      end)

    multi =
      Ecto.Multi.insert(multi, :wh_agent_survey, fn %{wh_survey: wh_survey} ->
        agent_survey_attrs
        |> Map.put(:wh_survey_id, wh_survey.id)
        |> then(&WhAgentSurvey.changeset(%WhAgentSurvey{}, &1))
      end)
      |> Audit.multi(:wh_agent_survey, audit_attrs(audit, "insert", "wh_agent_survey"))

    multi =
      observations
      |> Enum.reduce(multi, fn {kind, rows}, multi ->
        rows
        |> Enum.with_index()
        |> Enum.reduce(multi, fn {attrs, index}, multi ->
          add_agent_observation(multi, kind, attrs, index, audit)
        end)
      end)

    case Repo.transaction(multi) do
      {:ok, %{site_survey: survey}} -> {:ok, survey}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def create_coverage_estimate(attrs, audit \\ %{}) do
    insert_one(
      :coverage_estimate,
      CoverageEstimate.changeset(%CoverageEstimate{}, attrs),
      audit,
      "coverage_estimate"
    )
  end

  def create_wh_survey(attrs, audit \\ %{}) do
    insert_one(
      :wh_survey,
      WhSurvey.changeset(%WhSurvey{}, attrs),
      audit,
      "wh_survey"
    )
  end

  def create_site_survey_agent(attrs, audit \\ %{}) do
    insert_one(
      :site_survey_agent,
      SiteSurveyAgent.changeset(%SiteSurveyAgent{}, attrs),
      audit,
      "site_survey_agent"
    )
  end

  def create_other_weed_present(attrs, audit \\ %{}) do
    insert_one(
      :other_weed_present,
      OtherWeedPresent.changeset(%OtherWeedPresent{}, attrs),
      audit,
      "other_weed_present"
    )
  end

  def approve_site_survey(%SiteSurvey{} = survey, approver_email, audit \\ %{}) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    attrs = %{
      approved: true,
      approved_by: approver_email,
      approved_at: now,
      updated_by: approver_email
    }

    Ecto.Multi.new()
    |> Ecto.Multi.update(:site_survey, SiteSurvey.changeset(survey, attrs))
    |> Audit.multi(
      :site_survey,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:actor_email, approver_email)
      |> Map.put(:action, "approve")
      |> Map.put(:entity_type, "site_survey")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{site_survey: updated}} -> {:ok, updated}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def update_site_survey(%SiteSurvey{} = survey, attrs, audit \\ %{}) do
    attrs =
      attrs
      |> Map.new()
      |> Map.put(:approved, false)
      |> Map.put(:approved_by, nil)
      |> Map.put(:approved_at, nil)

    Ecto.Multi.new()
    |> Ecto.Multi.update(:site_survey, SiteSurvey.changeset(survey, attrs))
    |> Audit.multi(
      :site_survey,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put(:action, "update")
      |> Map.put(:entity_type, "site_survey")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{site_survey: updated}} -> {:ok, updated}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def update_survey_coverage(%SiteSurvey{} = survey, attrs, audit \\ %{}) do
    case Repo.get_by(CoverageEstimate, site_survey_id: survey.id) do
      nil ->
        :ok

      estimate ->
        Ecto.Multi.new()
        |> Ecto.Multi.update(:coverage_estimate, CoverageEstimate.changeset(estimate, attrs))
        |> Audit.multi(
          :coverage_estimate,
          audit
          |> Map.put_new(:source, "web")
          |> Map.put(:action, "update")
          |> Map.put(:entity_type, "coverage_estimate")
        )
        |> Repo.transaction()
        |> case do
          {:ok, _changes} -> :ok
          {:error, _step, changeset, _changes} -> {:error, changeset}
        end
    end
  end

  def delete_site_survey(%SiteSurvey{} = survey, audit \\ %{}) do
    survey = Repo.preload(survey, :attachments)
    attachments = survey.attachments
    stored_file_ids = Enum.map(attachments, & &1.stored_file_id)

    Ecto.Multi.new()
    |> Ecto.Multi.delete(:site_survey, survey)
    |> Audit.multi(
      :site_survey,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put(:action, "delete")
      |> Map.put(:entity_type, "site_survey")
    )
    |> Repo.transaction()
    |> case do
      {:ok, _changes} ->
        Enum.each(attachments, fn attachment ->
          Audit.record(
            audit
            |> Map.put_new(:source, "web")
            |> Map.put(:action, "delete")
            |> Map.put(:entity_type, "attachment")
            |> Map.put(:entity_id, to_string(attachment.id))
          )
        end)

        Enum.each(stored_file_ids, &Files.delete_if_orphaned(&1, audit))
        {:ok, survey}

      {:error, _step, changeset, _changes} ->
        {:error, changeset}
    end
  end

  defp resolve_location(name, point, audit) do
    case Repo.get_by(Location, name: name) do
      nil -> Geography.create_location(%{name: name, coordinates: point}, audit)
      location -> {:ok, location}
    end
  end

  defp resolve_site(location, name, audit) do
    case Repo.get_by(Site, location_id: location.id, name: name) do
      nil ->
        Geography.create_site(
          %{location_id: location.id, name: name, resolution_status: "pending"},
          audit
        )

      site ->
        {:ok, site}
    end
  end

  defp attach_files(_survey, [], _audit), do: :ok

  defp attach_files(survey, attachments, audit) do
    attachments
    |> Enum.with_index()
    |> Enum.reduce_while(:ok, fn {attachment, index}, :ok ->
      file = Map.fetch!(attachment, :file)
      kind = Map.fetch!(attachment, :kind)

      case Files.attach(file, %{site_survey_id: survey.id}, kind, index, audit) do
        {:ok, _attachment} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp add_hierarchy(location, date, params, audit) do
    country = present_string(params["country"])
    province = present_string(params["province"])
    date = date || Date.utc_today()

    with {:ok, country_version} <-
           ensure_unit_version("country", country, date, nil, audit),
         {:ok, region_version} <-
           ensure_unit_version(
             "region",
             province,
             date,
             country_version && country_version.id,
             audit
           ),
         :ok <- ensure_assignment(location, "country", country_version, date, audit),
         :ok <- ensure_assignment(location, "region", region_version, date, audit) do
      :ok
    end
  end

  defp ensure_unit_version(_level, nil, _date, _parent_id, _audit), do: {:ok, nil}

  defp ensure_unit_version(level, name, date, parent_id, audit) do
    name = present_string(name)

    if is_nil(name) do
      {:ok, nil}
    else
      with {:ok, unit} <- ensure_unit(level, name, audit) do
        case Repo.get_by(CbcData.Geography.AdministrativeUnitVersion,
               unit_id: unit.id,
               name: name
             ) do
          nil ->
            Geography.create_unit_version(
              %{
                unit_id: unit.id,
                name: name,
                valid_from: date,
                parent_unit_version_id: parent_id
              },
              audit
            )

          version ->
            {:ok, version}
        end
      end
    end
  end

  defp ensure_unit(level, name, audit) do
    case Repo.get_by(CbcData.Geography.AdministrativeUnit, level: level, current_name: name) do
      nil ->
        Geography.create_administrative_unit(
          %{level: level, current_name: name},
          audit
        )

      unit ->
        {:ok, unit}
    end
  end

  defp ensure_assignment(_location, _level, nil, _date, _audit), do: :ok

  defp ensure_assignment(location, level, version, date, audit) do
    case Repo.get_by(CbcData.Geography.LocationHierarchyAssignment,
           location_id: location.id,
           level: level,
           administrative_unit_version_id: version.id
         ) do
      nil ->
        case Geography.assign_location(
               %{
                 location_id: location.id,
                 level: level,
                 administrative_unit_version_id: version.id,
                 valid_from: date,
                 method: "legacy",
                 source: "web"
               },
               audit
             ) do
          {:ok, _assignment} -> :ok
          {:error, reason} -> {:error, reason}
        end

      _assignment ->
        :ok
    end
  end

  defp add_weed_surveys(survey, params, audit) do
    names =
      [present_string(params["weed"]) | present_names(params["weeds"])]
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    Enum.reduce_while(names, :ok, fn name, :ok ->
      with {:ok, weed} <- resolve_weed(name, audit),
           :ok <- ensure_weed_survey(survey, weed, infer_kind(name), audit) do
        {:cont, :ok}
      else
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp add_other_weeds(survey, params, audit) do
    params
    |> present_names("otherWeeds")
    |> Enum.reduce_while(:ok, fn name, :ok ->
      with {:ok, weed} <- resolve_weed(name, audit),
           :ok <- ensure_other_weed_present(survey, weed, audit) do
        {:cont, :ok}
      else
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp add_control_agent(survey, params, audit) do
    case present_string(params["controlAgent"]) do
      nil ->
        :ok

      name ->
        with {:ok, agent} <- resolve_agent(name, audit) do
          case Repo.get_by(SiteSurveyAgent,
                 site_survey_id: survey.id,
                 agent_id: agent.id,
                 kind: "control"
               ) do
            nil ->
              case create_site_survey_agent(
                     %{site_survey_id: survey.id, agent_id: agent.id, kind: "control"},
                     audit
                   ) do
                {:ok, _link} -> :ok
                {:error, reason} -> {:error, reason}
              end

            _link ->
              :ok
          end
        end
    end
  end

  defp ensure_weed_survey(survey, weed, kind, audit) do
    case Repo.get_by(WeedSurvey, site_survey_id: survey.id, weed_id: weed.id) do
      nil ->
        case create_weed_survey(
               %{site_survey_id: survey.id, weed_id: weed.id, kind: kind},
               audit
             ) do
          {:ok, _weed_survey} -> :ok
          {:error, reason} -> {:error, reason}
        end

      _weed_survey ->
        :ok
    end
  end

  defp ensure_other_weed_present(survey, weed, audit) do
    case Repo.get_by(OtherWeedPresent, site_survey_id: survey.id, weed_id: weed.id) do
      nil ->
        case create_other_weed_present(
               %{site_survey_id: survey.id, weed_id: weed.id},
               audit
             ) do
          {:ok, _present} -> :ok
          {:error, reason} -> {:error, reason}
        end

      _present ->
        :ok
    end
  end

  defp resolve_weed(name, audit) do
    case find_weed(name) do
      nil -> ReferenceData.create(Weed, %{common_name: name}, audit)
      weed -> {:ok, weed}
    end
  end

  defp find_weed(name) do
    Repo.get_by(Weed, common_name: name) ||
      Repo.get_by(Weed, scientific_name: name) ||
      Repo.one(
        from(w in Weed,
          join: alias_record in assoc(w, :aliases),
          where: alias_record.alias == ^name,
          limit: 1
        )
      )
  end

  defp resolve_agent(name, audit) do
    case find_agent(name) do
      nil -> ReferenceData.create(Agent, %{common_name: name}, audit)
      agent -> {:ok, agent}
    end
  end

  defp find_agent(name) do
    Repo.get_by(Agent, common_name: name) ||
      Repo.get_by(Agent, scientific_name: name) ||
      Repo.one(
        from(a in Agent,
          join: alias_record in assoc(a, :aliases),
          where: alias_record.alias == ^name,
          limit: 1
        )
      )
  end

  defp present_names(params, key), do: present_names(params[key])

  defp present_names(value) when is_list(value) do
    value
    |> Enum.flat_map(fn
      %{"name" => name, "present" => true} -> [present_string(name)]
      %{name: name, present: true} -> [present_string(name)]
      _ -> []
    end)
    |> Enum.reject(&is_nil/1)
  end

  defp present_names(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, decoded} -> present_names(decoded)
      _ -> []
    end
  end

  defp present_names(_value), do: []

  defp parse_date(nil), do: {:error, :invalid_date}

  defp parse_date(%Date{} = date), do: {:ok, date}

  defp parse_date(value) when is_binary(value) do
    value = String.trim(value)

    case Regex.run(~r/^(\d{2})\/(\d{2})\/(\d{4})$/, value) do
      [_, month, day, year] ->
        with {month, ""} <- Integer.parse(month),
             {day, ""} <- Integer.parse(day),
             {year, ""} <- Integer.parse(year),
             {:ok, date} <- Date.new(year, month, day) do
          {:ok, date}
        else
          _ -> {:error, :invalid_date}
        end

      _ ->
        case Date.from_iso8601(value) do
          {:ok, date} -> {:ok, date}
          _ -> {:error, :invalid_date}
        end
    end
  end

  defp parse_point(%Geo.Point{} = point), do: {:ok, point}

  defp parse_point(%{"type" => "Point", "coordinates" => [lon, lat]}) do
    point(lon, lat)
  end

  defp parse_point(%{type: "Point", coordinates: [lon, lat]}) do
    point(lon, lat)
  end

  defp parse_point(value) when is_binary(value) do
    case String.split(value, ",") do
      [lat, lon] -> point(lon, lat)
      _ -> {:error, :invalid_coordinates}
    end
  end

  defp parse_point(_value), do: {:error, :invalid_coordinates}

  defp point(lon, lat) do
    with {lon, ""} <- parse_float(lon),
         {lat, ""} <- parse_float(lat),
         true <- lat >= -90 and lat <= 90 and lon >= -180 and lon <= 180 do
      {:ok, %Geo.Point{coordinates: {lon, lat}, srid: 4326}}
    else
      _ -> {:error, :invalid_coordinates}
    end
  end

  defp parse_float(value) when is_float(value), do: {value, ""}
  defp parse_float(value) when is_integer(value), do: {value * 1.0, ""}

  defp parse_float(value) when is_binary(value) do
    case Float.parse(String.trim(value)) do
      {number, ""} -> {number, ""}
      _ -> :error
    end
  end

  defp parse_float(_value), do: :error

  defp present_string(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      "Select a province" -> nil
      trimmed -> trimmed
    end
  end

  defp present_string(_value), do: nil

  def infer_kind(nil), do: "other"

  def infer_kind(name) when is_binary(name) do
    name = String.downcase(name)

    cond do
      String.contains?(name, "hyacinth") or String.contains?(name, "eichhornia") ->
        "water_hyacinth"

      String.contains?(name, "lettuce") or String.contains?(name, "stratiotes") ->
        "water_lettuce"

      String.contains?(name, "salvinia") ->
        "salvinia"

      String.contains?(name, "azolla") ->
        "azolla"

      String.contains?(name, "parrot") ->
        "parrots_feather"

      true ->
        "other"
    end
  end

  def infer_kind(_name), do: "other"

  defp insert_one(key, changeset, audit, entity_type) do
    Ecto.Multi.new()
    |> Ecto.Multi.insert(key, changeset)
    |> Audit.multi(
      key,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:action, "insert")
      |> Map.put(:entity_type, entity_type)
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{^key => entity}} -> {:ok, entity}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  defp add_survey_row(multi, row, index, audit) do
    weed_key = :"weed_survey_#{index}"

    multi
    |> Ecto.Multi.insert(weed_key, fn %{site_survey: survey} ->
      WeedSurvey.changeset(%WeedSurvey{}, %{
        site_survey_id: survey.id,
        weed_id: row.weed_id,
        kind: row.kind,
        notes: Map.get(row, :notes)
      })
    end)
    |> Audit.multi(weed_key, audit_attrs(audit, "insert", "weed_survey"))
    |> add_coverage_estimate(row, weed_key, index, audit)
    |> add_weed_survey_agent(row, weed_key, index, audit)
  end

  defp add_coverage_estimate(multi, row, weed_key, index, audit) do
    if is_nil(Map.get(row, :percentage_cover)) and is_nil(Map.get(row, :raw_value)) do
      multi
    else
      coverage_key = :"coverage_estimate_#{index}"

      multi
      |> Ecto.Multi.insert(coverage_key, fn %{^weed_key => weed_survey} ->
        CoverageEstimate.changeset(%CoverageEstimate{}, %{
          site_survey_id: weed_survey.site_survey_id,
          weed_id: weed_survey.weed_id,
          percentage_cover: Map.get(row, :percentage_cover),
          raw_value: Map.get(row, :raw_value)
        })
      end)
      |> Audit.multi(
        coverage_key,
        audit_attrs(audit, "insert", "coverage_estimate")
      )
    end
  end

  defp add_weed_survey_agent(multi, row, weed_key, index, audit) do
    case Map.get(row, :agent_id) do
      nil ->
        multi

      agent_id ->
        agent_key = :"weed_survey_agent_#{index}"

        multi
        |> Ecto.Multi.insert(agent_key, fn %{^weed_key => weed_survey} ->
          WeedSurveyAgent.changeset(%WeedSurveyAgent{}, %{
            weed_survey_id: weed_survey.id,
            agent_id: agent_id,
            notes: Map.get(row, :agent_notes) || Map.get(row, :notes)
          })
        end)
        |> Audit.multi(
          agent_key,
          audit_attrs(audit, "insert", "weed_survey_agent")
        )
    end
  end

  defp add_agent_observation(multi, :weevils, attrs, index, audit) do
    add_agent_observation(
      multi,
      attrs,
      index,
      :weevil_observation,
      WeevilObservation,
      :wh_agents_survey_id,
      "weevil_observation",
      audit
    )
  end

  defp add_agent_observation(multi, :moth, attrs, index, audit) do
    add_agent_observation(
      multi,
      attrs,
      index,
      :moth_observation,
      MothObservation,
      :wh_agents_survey_id,
      "moth_observation",
      audit
    )
  end

  defp add_agent_observation(multi, :mites, attrs, index, audit) do
    add_agent_observation(
      multi,
      attrs,
      index,
      :mite_observation,
      MiteObservation,
      :wh_agents_survey_id,
      "mite_observation",
      audit
    )
  end

  defp add_agent_observation(multi, :mirids, attrs, index, audit) do
    add_agent_observation(
      multi,
      attrs,
      index,
      :mirid_observation,
      MiridObservation,
      :wh_agents_survey_id,
      "mirid_observation",
      audit
    )
  end

  defp add_agent_observation(multi, :pathogens, attrs, index, audit) do
    add_agent_observation(
      multi,
      attrs,
      index,
      :pathogen_observation,
      PathogenObservation,
      :wh_agents_survey_id,
      "pathogen_observation",
      audit
    )
  end

  defp add_agent_observation(
         multi,
         attrs,
         index,
         key_prefix,
         schema,
         foreign_key,
         entity_type,
         audit
       ) do
    key = :"#{key_prefix}_#{index}"

    multi
    |> Ecto.Multi.insert(key, fn %{wh_agent_survey: survey} ->
      attrs
      |> Map.put(foreign_key, survey.id)
      |> then(&schema.changeset(struct(schema), &1))
    end)
    |> Audit.multi(key, audit_attrs(audit, "insert", entity_type))
  end

  defp audit_attrs(audit, action, entity_type) do
    audit
    |> Map.put_new(:source, "web")
    |> Map.put_new(:action, action)
    |> Map.put(:entity_type, entity_type)
  end
end
