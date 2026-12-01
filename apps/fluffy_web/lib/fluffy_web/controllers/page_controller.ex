defmodule FluffyWeb.PageController do
  require Logger
  alias CbcData.FormOptions
  alias FluffyWeb.ControllerHelpers
  alias WaterWeeds.MongoDBClient
  use FluffyWeb, :controller

  def home(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home,
      layout: false,
      conn: conn,
      js_file: conn.private[:javascript],
      is_admin: get_session(conn, :role) == "admin",
      profile: get_session(conn, :profile),
      oauth_url: "/auth/google"
    )
  end

  def upload(conn, params) do
    missing_fields = ControllerHelpers.missing_required_fields(params)

    cond do
      missing_fields != [] ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          error: "Missing required fields",
          fields: missing_fields
        })

      not ControllerHelpers.valid_date?(params["date"]) ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          error: "Invalid date",
          message: "Date must be a valid date in MM/DD/YYYY format"
        })

      true ->
        case ControllerHelpers.normalize_location(params) do
          {:ok, normalized_params} ->
            process_upload(conn, normalized_params)

          {:error, reason} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{
              error: "Invalid geospatial coordinates",
              message: "Please provide a valid latitude and longitude pair.",
              reason: reason
            })
        end
    end
  end

  defp process_upload(conn, params) do
    if FluffyWeb.DataBackend.sql?() do
      process_sql_upload(conn, params)
    else
      process_mongo_upload(conn, params)
    end
  end

  defp process_sql_upload(conn, params) do
    profile = get_session(conn, :profile)
    user_email = if profile, do: Map.get(profile, :email), else: nil
    audit = %{source: "web", actor_email: user_email}

    with {:ok, photo_attachments} <-
           store_upload_files(uploaded_files(params["photos"]), "photo", audit),
         {:ok, publication_attachments} <-
           store_upload_files(uploaded_files(params["publications"]), "publication", audit),
         params <-
           params
           |> Map.delete("_csrf_token")
           |> Map.put("created_by", user_email),
         {:ok, survey} <-
           CbcData.Surveys.create_from_legacy_params(
             params,
             photo_attachments ++ publication_attachments,
             audit
           ) do
      conn
      |> put_status(:ok)
      |> json(%{status: "success", id: to_string(survey.id)})
    else
      {:error, %Ecto.Changeset{} = changeset} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          error: "Failed to create document",
          message: inspect(changeset.errors)
        })

      {:error, reason} ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Failed to create document", message: inspect(reason)})
    end
  end

  defp uploaded_files(nil), do: []
  defp uploaded_files(%Plug.Upload{} = upload), do: [upload]

  defp uploaded_files(uploads) when is_list(uploads),
    do: Enum.filter(uploads, &match?(%Plug.Upload{}, &1))

  defp uploaded_files(uploads) when is_map(uploads),
    do: uploads |> Map.values() |> uploaded_files()

  defp uploaded_files(_), do: []

  defp store_upload_files(files, kind, audit) do
    files
    |> Enum.reduce_while({:ok, []}, fn
      %Plug.Upload{path: path, filename: filename, content_type: content_type}, {:ok, acc} ->
        with :ok <- validate_upload_type(content_type, kind),
             {:ok, binary} <- File.read(path),
             {:ok, file} <-
               CbcData.Files.store(binary, filename,
                 kind: kind,
                 content_type: content_type,
                 audit: audit
               ) do
          {:cont, {:ok, [%{file: file, kind: kind} | acc]}}
        else
          {:error, reason} -> {:halt, {:error, reason}}
        end
    end)
    |> case do
      {:ok, attachments} -> {:ok, Enum.reverse(attachments)}
      error -> error
    end
  end

  defp validate_upload_type(content_type, "photo") when is_binary(content_type) do
    if String.starts_with?(content_type, "image/") do
      :ok
    else
      {:error, {:invalid_upload_type, :photo}}
    end
  end

  defp validate_upload_type("application/pdf", "publication"), do: :ok
  defp validate_upload_type(_content_type, kind), do: {:error, {:invalid_upload_type, kind}}

  defp process_mongo_upload(conn, params) do
    photos_param = params["photos"] || []
    publications_param = params["publications"] || []
    profile = get_session(conn, :profile)
    user_email = if profile, do: Map.get(profile, :email), else: nil

    # Process the photos and get their file IDs or any metadata
    photos =
      cond do
        is_list(photos_param) ->
          photos_param

        match?(%Plug.Upload{}, photos_param) ->
          [photos_param]

        is_map(photos_param) ->
          photos_param
          |> Map.values()

        true ->
          []
      end

    publications =
      cond do
        is_list(publications_param) ->
          publications_param

        match?(%Plug.Upload{}, publications_param) ->
          [publications_param]

        is_map(publications_param) ->
          Map.values(publications_param)

        true ->
          []
      end

    processed_photos =
      Enum.map(photos, fn %Plug.Upload{
                            path: file_path,
                            filename: filename,
                            content_type: content_type
                          } ->
        case File.read(file_path) do
          {:ok, binary_data} ->
            # Log and upload the image with the appropriate metadata
            Logger.debug("Uploading photo: #{filename}, content_type: #{content_type}")

            case MongoDBClient.upload_image(filename, binary_data, %{content_type: content_type}) do
              {:ok, file_id} ->
                # Inspect and return the ObjectId of the uploaded image
                IO.inspect(file_id, label: "Uploaded photo ObjectId")
                BSON.ObjectId.encode!(file_id)

              {:error, reason} ->
                Logger.error("Failed to upload photo: #{inspect(reason)}")
                nil
            end

          {:error, reason} ->
            Logger.error("Failed to read photo file: #{inspect(reason)}")
            nil
        end
      end)
      # Filter out any failed uploads (nil values)
      |> Enum.filter(&(&1 != nil))
      |> IO.inspect(label: "Processed photo ObjectIds")

    processed_publications =
      Enum.map(publications, fn %Plug.Upload{
                                  path: file_path,
                                  filename: filename,
                                  content_type: content_type
                                } ->
        cond do
          content_type != "application/pdf" ->
            Logger.error("Rejected non-PDF publication: #{filename}")
            nil

          true ->
            case File.read(file_path) do
              {:ok, binary_data} ->
                Logger.debug("Uploading publication: #{filename}")

                case MongoDBClient.upload_file(
                       filename,
                       binary_data,
                       %{content_type: content_type, type: "publication"}
                     ) do
                  {:ok, file_id} ->
                    BSON.ObjectId.encode!(file_id)

                  {:error, reason} ->
                    Logger.error("Failed to upload publication: #{inspect(reason)}")
                    nil
                end

              {:error, reason} ->
                Logger.error("Failed to read publication file: #{inspect(reason)}")
                nil
            end
        end
      end)
      |> Enum.filter(& &1)
      |> IO.inspect(label: "Processed publication ObjectIds")

    # Remove the CSRF token from the params (it should not be inserted into the database)
    cleaned_params =
      params
      |> Map.delete("_csrf_token")
      # Insert the survey data along with processed photo IDs into the "Surveys" collection
      |> Map.put("photos", processed_photos)
      |> Map.put("publications", processed_publications)
      |> Map.put("userLogin", user_email)
      |> FluffyWeb.ControllerHelpers.add_date_dt()

    case MongoDBClient.insert_document("Surveys", cleaned_params) do
      {:ok, %{inserted_id: bson_id}} ->
        # Inspect the document ID after insertion
        IO.inspect(bson_id, label: "Document stored with ID")
        Logger.debug("Document successfully inserted.")

        conn
        |> put_status(:ok)
        |> json(%{
          status: "success",
          id: BSON.ObjectId.encode!(bson_id)
        })

      {:error, reason} ->
        # Inspect the error reason if the insertion fails
        IO.inspect(reason, label: "Insertion error reason")

        conn
        |> put_status(:unprocessable_entity)
        |> json(%{error: "Failed to create document", reason: reason})
    end
  end

  def uploading(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def survey_forms(conn, _params) do
    render(conn, :home,
      layout: false,
      js_file: "survey_forms",
      form_options: FormOptions.all(),
      profile: get_session(conn, :profile)
    )
  end

  def create_site_inspection(conn, params) do
    with {:ok, payload} <- form_payload(params),
         {:ok, site_id} <- parse_integer(payload["siteId"]),
         {:ok, inspected_on} <- parse_required_date(payload["inspectedOn"] || payload["date"]),
         {:ok, observations} <- decode_observations(payload["weeds"]),
         {:ok, photos} <- store_photos(params, audit_for(conn)) do
      attrs = %{
        site_id: site_id,
        inspected_on: inspected_on,
        comments: present_string(payload["comments"])
      }

      case CbcData.Surveys.create_site_inspection_bundle(
             attrs,
             observations,
             audit_for(conn)
           ) do
        {:ok, inspection} ->
          with :ok <- attach_photos(photos, %{site_inspection_id: inspection.id}, audit_for(conn)) do
            conn
            |> put_status(:ok)
            |> json(%{status: "success", id: to_string(inspection.id)})
          end

        {:error, changeset} ->
          form_error(conn, "Could not save site inspection", changeset)
      end
    else
      {:error, reason} -> form_error(conn, "Invalid site inspection", reason)
    end
  end

  def create_survey(conn, params) do
    with {:ok, payload} <- form_payload(params),
         {:ok, site_id} <- parse_integer(payload["siteId"]),
         {:ok, surveyed_on} <- parse_required_date(payload["surveyedOn"] || payload["date"]),
         {:ok, rows} <- decode_survey_rows(payload["rows"]),
         {:ok, survey_agent_ids} <- decode_integer_list(payload["surveyAgentIds"]),
         {:ok, photos} <- store_photos(params, audit_for(conn)) do
      actor = audit_actor(conn)

      attrs = %{
        site_id: site_id,
        surveyed_on: surveyed_on,
        survey_year: surveyed_on.year,
        date_precision: "exact",
        survey_type: present_string(payload["surveyType"]),
        notes: present_string(payload["notes"]),
        weather: present_string(payload["weather"]),
        data_capturer: present_string(payload["dataCapturer"]) || actor,
        created_by: actor,
        updated_by: actor,
        source: "web"
      }

      case CbcData.Surveys.create_survey_bundle(attrs, rows, audit_for(conn), survey_agent_ids) do
        {:ok, survey} ->
          with :ok <- attach_photos(photos, %{site_survey_id: survey.id}, audit_for(conn)) do
            conn
            |> put_status(:ok)
            |> json(%{status: "success", id: to_string(survey.id)})
          end

        {:error, changeset} ->
          form_error(conn, "Could not save survey", changeset)
      end
    else
      {:error, reason} -> form_error(conn, "Invalid survey", reason)
    end
  end

  def create_water_hyacinth(conn, params) do
    # Existing function body follows below.
    do_create_water_hyacinth(conn, params)
  end

  def create_agent_release(conn, params) do
    with {:ok, payload} <- form_payload(params),
         {:ok, site_id} <- parse_integer(payload["siteId"]),
         {:ok, agent_id} <- parse_integer(payload["agentId"]),
         {:ok, date_released} <- parse_optional_date(payload["dateReleased"]),
         {:ok, release_year} <- parse_optional_integer(payload["releaseYear"]),
         {:ok, number_released} <- parse_optional_integer(payload["numberReleased"]),
         {:ok, implementer_id} <- resolve_implementer(payload, audit_for(conn)),
         {:ok, rearing_entity_id} <- resolve_rearing_entity(payload, audit_for(conn)),
         {:ok, photos} <- store_photos(params, audit_for(conn)) do
      if is_nil(date_released) and is_nil(release_year) do
        form_error(conn, "Invalid agent release", :release_date_required)
      else
        attrs = %{
          site_id: site_id,
          agent_id: agent_id,
          date_released: date_released,
          release_year: release_year || (date_released && date_released.year),
          number_released: number_released,
          contact_name: present_string(payload["contactName"]),
          note: present_string(payload["notes"]),
          implementer_id: implementer_id,
          rearing_entity_id: rearing_entity_id,
          legacy_agent_text: present_string(payload["legacyAgentText"])
        }

        case CbcData.Surveys.create_agent_release(attrs, audit_for(conn)) do
          {:ok, release} ->
            with :ok <- attach_photos(photos, %{agent_release_id: release.id}, audit_for(conn)) do
              conn
              |> put_status(:ok)
              |> json(%{status: "success", id: to_string(release.id)})
            end

          {:error, changeset} ->
            form_error(conn, "Could not save agent release", changeset)
        end
      end
    else
      {:error, reason} -> form_error(conn, "Invalid agent release", reason)
    end
  end

  def save_site(conn, params) do
    with {:ok, payload} <- form_payload(params),
         {:ok, site_id} <- parse_optional_integer(payload["siteId"]),
         {:ok, latitude} <- parse_optional_float(payload["latitude"]),
         {:ok, longitude} <- parse_optional_float(payload["longitude"]),
         {:ok, point} <- site_point(latitude, longitude),
         site_name when is_binary(site_name) <- present_string(payload["siteName"]) do
      location_name = present_string(payload["locationName"]) || site_name
      audit = audit_for(conn)

      site_attrs = %{
        name: site_name,
        water_body: present_string(payload["waterBody"]),
        river_system: present_string(payload["riverSystem"]),
        legacy_province: present_string(payload["province"]),
        legacy_country_id: present_string(payload["countryId"]),
        legacy_region_id: present_string(payload["regionId"]),
        legacy_municipality_id: present_string(payload["municipalityId"]),
        qdgc: present_string(payload["qdgc"]),
        contact_text: present_string(payload["contactText"]),
        comments: present_string(payload["comments"]),
        resolution_status: "verified"
      }

      site_attrs = if point, do: Map.put(site_attrs, :coordinates, point), else: site_attrs

      save_site_record(site_id, site_attrs, location_name, point, audit, conn)
    else
      _ -> form_error(conn, "Invalid site", :invalid_site)
    end
  end

  defp do_create_water_hyacinth(conn, params) do
    with {:ok, payload} <- form_payload(params),
         {:ok, site_id} <- parse_integer(payload["siteId"]),
         {:ok, weed_id} <- parse_integer(payload["weedId"]),
         {:ok, surveyed_on} <- parse_required_date(payload["surveyedOn"] || payload["date"]),
         {:ok, quadrats} <- decode_rows(payload["quadrats"]),
         {:ok, plants} <- decode_rows(payload["plants"]),
         {:ok, weevils} <- decode_rows(payload["weevils"]),
         {:ok, moth} <- decode_rows(payload["moth"]),
         {:ok, mites} <- decode_rows(payload["mites"]),
         {:ok, mirids} <- decode_rows(payload["mirids"]),
         {:ok, pathogens} <- decode_rows(payload["pathogens"]),
         {:ok, photos} <- store_photos(params, audit_for(conn)) do
      actor = audit_actor(conn)

      survey_attrs = %{
        site_id: site_id,
        surveyed_on: surveyed_on,
        survey_year: surveyed_on.year,
        date_precision: "exact",
        survey_type: "Water hyacinth survey",
        notes: present_string(payload["notes"]),
        weather: present_string(payload["weather"]),
        data_capturer: present_string(payload["dataCapturer"]) || actor,
        created_by: actor,
        updated_by: actor,
        source: "web"
      }

      wh_attrs = %{
        site_cover: payload["siteCover"],
        mat_sample_size: payload["matSampleSize"],
        notes: present_string(payload["whNotes"])
      }

      agent_survey_attrs = %{
        adult_mirids: payload["adultMirids"],
        approx_mirids: payload["approxMirids"]
      }

      observations = %{
        weevils: weevils |> Enum.map(&normalize_weevil/1) |> Enum.filter(&keep_agent_row?/1),
        moth: moth |> Enum.map(&normalize_moth/1) |> Enum.filter(&keep_agent_row?/1),
        mites: mites |> Enum.map(&normalize_mite/1) |> Enum.filter(&keep_agent_row?/1),
        mirids: mirids |> Enum.map(&normalize_mirid/1) |> Enum.filter(&keep_agent_row?/1),
        pathogens: pathogens |> Enum.map(&normalize_pathogen/1) |> Enum.filter(&keep_agent_row?/1)
      }

      quadrats = quadrats |> Enum.map(&normalize_quadrat/1) |> Enum.filter(&keep_quadrat?/1)
      plants = plants |> Enum.map(&normalize_plant/1) |> Enum.filter(&keep_plant?/1)

      case CbcData.Surveys.create_water_hyacinth_bundle(
             survey_attrs,
             weed_id,
             wh_attrs,
             quadrats,
             plants,
             agent_survey_attrs,
             observations,
             audit_for(conn)
           ) do
        {:ok, survey} ->
          with :ok <- attach_photos(photos, %{site_survey_id: survey.id}, audit_for(conn)) do
            conn
            |> put_status(:ok)
            |> json(%{status: "success", id: to_string(survey.id)})
          end

        {:error, changeset} ->
          form_error(conn, "Could not save water hyacinth survey", changeset)
      end
    else
      {:error, reason} -> form_error(conn, "Invalid water hyacinth survey", reason)
    end
  end

  defp decode_observations(nil), do: {:ok, []}

  defp decode_observations(value) do
    with {:ok, observations} <- decode_list(value) do
      {:ok,
       Enum.map(observations, fn observation ->
         %{
           weed_id: get_param(observation, "weedId"),
           status: get_param(observation, "status"),
           notes: present_string(get_param(observation, "notes"))
         }
       end)}
    end
  end

  defp decode_survey_rows(nil), do: {:ok, []}

  defp decode_survey_rows(value) do
    with {:ok, rows} <- decode_list(value),
         {:ok, rows} <- normalize_survey_rows(rows) do
      if rows == [] do
        {:error, :no_weed_rows}
      else
        weed_ids = Enum.map(rows, & &1.weed_id)

        if length(weed_ids) == length(Enum.uniq(weed_ids)) do
          {:ok, rows}
        else
          {:error, :duplicate_weed}
        end
      end
    end
  end

  defp normalize_survey_rows(rows) do
    rows
    |> Enum.reduce_while({:ok, []}, fn row, {:ok, acc} ->
      with {:ok, weed_id} <- parse_integer(get_param(row, "weedId")),
           {:ok, kind} <- CbcData.Surveys.weed_kind_for(weed_id),
           {:ok, coverage} <- parse_coverage(get_param(row, "coverage")),
           {:ok, agent_id} <- parse_optional_integer(get_param(row, "agentId")) do
        normalized = %{
          weed_id: weed_id,
          kind: kind,
          percentage_cover: coverage.percentage_cover,
          raw_value: coverage.raw_value,
          agent_id: agent_id,
          notes: present_string(get_param(row, "notes"))
        }

        {:cont, {:ok, [normalized | acc]}}
      else
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, rows} -> {:ok, Enum.reverse(rows)}
      error -> error
    end
  end

  defp decode_list(value) when is_list(value), do: {:ok, value}

  defp decode_list(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, decoded} when is_list(decoded) -> {:ok, decoded}
      _ -> {:error, :invalid_list}
    end
  end

  defp decode_list(_value), do: {:error, :invalid_list}

  defp decode_integer_list(nil), do: {:ok, []}

  defp decode_integer_list(value) do
    with {:ok, values} <- decode_list(value) do
      values
      |> Enum.reduce_while({:ok, []}, fn value, {:ok, acc} ->
        case parse_integer(value) do
          {:ok, integer} -> {:cont, {:ok, [integer | acc]}}
          {:error, reason} -> {:halt, {:error, reason}}
        end
      end)
      |> case do
        {:ok, integers} -> {:ok, Enum.reverse(integers)}
        error -> error
      end
    end
  end

  defp get_param(map, key) when is_map(map), do: Map.get(map, key)

  defp get_param(_map, _key), do: nil

  defp parse_integer(value) when is_integer(value), do: {:ok, value}

  defp parse_integer(value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {integer, ""} -> {:ok, integer}
      _ -> {:error, :invalid_id}
    end
  end

  defp parse_integer(_value), do: {:error, :invalid_id}

  defp parse_optional_integer(nil), do: {:ok, nil}
  defp parse_optional_integer(""), do: {:ok, nil}
  defp parse_optional_integer(value), do: parse_integer(value)

  defp parse_required_date(value) do
    case ControllerHelpers.parse_date_string(value) do
      %Date{} = date -> {:ok, date}
      _ -> {:error, :invalid_date}
    end
  end

  defp parse_coverage(nil), do: {:ok, %{percentage_cover: nil, raw_value: nil}}
  defp parse_coverage(""), do: {:ok, %{percentage_cover: nil, raw_value: nil}}

  defp parse_coverage(value) when is_binary(value) do
    value = String.trim(value)

    if value == "" do
      {:ok, %{percentage_cover: nil, raw_value: nil}}
    else
      case Float.parse(value) do
        {number, ""} ->
          {:ok, %{percentage_cover: Decimal.from_float(number), raw_value: nil}}

        _ ->
          {:ok, %{percentage_cover: nil, raw_value: value}}
      end
    end
  end

  defp parse_coverage(_value), do: {:error, :invalid_coverage}

  defp present_string(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp present_string(_value), do: nil

  defp audit_actor(conn) do
    case get_session(conn, :profile) do
      nil -> nil
      profile -> Map.get(profile, :email)
    end
  end

  defp audit_for(conn) do
    %{source: "web", actor_email: audit_actor(conn)}
  end

  defp form_error(conn, message, reason) do
    fields =
      case reason do
        %Ecto.Changeset{} = changeset ->
          Enum.map(changeset.errors, fn {field, {detail, _opts}} ->
            "#{field}: #{detail}"
          end)

        atom when is_atom(atom) ->
          [Atom.to_string(atom)]

        _ ->
          []
      end

    conn
    |> put_status(:unprocessable_entity)
    |> json(%{
      error: message,
      message: if(fields == [], do: inspect(reason), else: Enum.join(fields, ", ")),
      fields: fields
    })
  end

  defp form_payload(%{"payload" => payload}) when is_binary(payload) do
    case Jason.decode(payload) do
      {:ok, decoded} when is_map(decoded) -> {:ok, decoded}
      _ -> {:error, :invalid_payload}
    end
  end

  defp form_payload(params), do: {:ok, params}

  defp decode_rows(nil), do: {:ok, []}
  defp decode_rows(value) when is_list(value), do: {:ok, value}

  defp decode_rows(value) when is_binary(value) do
    case Jason.decode(value) do
      {:ok, decoded} when is_list(decoded) -> {:ok, decoded}
      _ -> {:error, :invalid_rows}
    end
  end

  defp decode_rows(_value), do: {:error, :invalid_rows}

  defp store_photos(params, audit) do
    store_upload_files(uploaded_files(params["photos"]), "photo", audit)
  end

  defp attach_photos([], _owner, _audit), do: :ok

  defp attach_photos(attachments, owner, audit) do
    attachments
    |> Enum.with_index()
    |> Enum.reduce_while(:ok, fn {%{file: file}, index}, :ok ->
      case CbcData.Files.attach(file, owner, "photo", index, audit) do
        {:ok, _attachment} -> {:cont, :ok}
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
  end

  defp normalize_quadrat(row) do
    %{
      quadrat_number: row_value(row, "quadratNumber"),
      individual_plants: row_value(row, "individualPlants"),
      above_living_biomass: row_value(row, "aboveLivingBiomass"),
      below_living_biomass: row_value(row, "belowLivingBiomass"),
      dead_biomass: row_value(row, "deadBiomass")
    }
  end

  defp keep_quadrat?(row) do
    Enum.any?(
      [
        row.individual_plants,
        row.above_living_biomass,
        row.below_living_biomass,
        row.dead_biomass
      ],
      &present_value?/1
    )
  end

  defp normalize_plant(row) do
    %{
      plant_number: row_value(row, "plantNumber"),
      plants_phenostage_id: row_value(row, "phenostageId"),
      longest_petiole: row_value(row, "longestPetiole"),
      leaf2_petiole_length: row_value(row, "leaf2PetioleLength"),
      leaf2_area: row_value(row, "leaf2Area"),
      leaf2_scars: row_value(row, "leaf2Scars"),
      leaf2_mines: row_value(row, "leaf2Mines"),
      mite_leaf5_damage: row_value(row, "miteLeaf5Damage"),
      mirid_leaf4_damage: row_value(row, "miridLeaf4Damage"),
      damage_notes: row_value(row, "damageNotes"),
      max_root_length: row_value(row, "maxRootLength"),
      num_ramets: row_value(row, "numRamets"),
      num_flowers: row_value(row, "numFlowers"),
      num_leaves: row_value(row, "numLeaves")
    }
  end

  defp keep_plant?(row) do
    Enum.any?(
      [
        row.longest_petiole,
        row.leaf2_petiole_length,
        row.leaf2_area,
        row.leaf2_scars,
        row.leaf2_mines,
        row.mite_leaf5_damage,
        row.mirid_leaf4_damage,
        row.damage_notes,
        row.max_root_length,
        row.num_ramets,
        row.num_flowers,
        row.num_leaves
      ],
      &present_value?/1
    )
  end

  defp normalize_weevil(row) do
    %{
      agent_id: row_value(row, "agentId"),
      present: row_value(row, "present"),
      feeding_scars: row_value(row, "feedingScars"),
      larvae_instar_1: row_value(row, "larvaeInstar1"),
      larvae_instar_2: row_value(row, "larvaeInstar2"),
      larvae_instar_3: row_value(row, "larvaeInstar3"),
      petioles_mined: row_value(row, "petiolesMined"),
      pupae: row_value(row, "pupae"),
      raw_notes: row_value(row, "notes")
    }
  end

  defp normalize_moth(row) do
    %{
      agent_id: row_value(row, "agentId"),
      present: row_value(row, "present"),
      larvae: row_value(row, "larvae"),
      pupae: row_value(row, "pupae"),
      petioles_mined: row_value(row, "petiolesMined"),
      raw_notes: row_value(row, "notes")
    }
  end

  defp normalize_mite(row) do
    %{
      agent_id: row_value(row, "agentId"),
      leaf_damage_scale_id: row_value(row, "leafDamageScaleId"),
      damage_percentage: row_value(row, "damagePercentage"),
      damage_notes: row_value(row, "damageNotes")
    }
  end

  defp normalize_mirid(row) do
    %{
      agent_id: row_value(row, "agentId"),
      leaf_damage_scale_id: row_value(row, "leafDamageScaleId"),
      nymphs: row_value(row, "nymphs"),
      damage_percentage: row_value(row, "damagePercentage"),
      damage_notes: row_value(row, "damageNotes")
    }
  end

  defp normalize_pathogen(row) do
    %{
      agent_id: row_value(row, "agentId"),
      present: row_value(row, "present"),
      pathogen_name: row_value(row, "pathogenName")
    }
  end

  defp keep_agent_row?(row) do
    present_value?(row.agent_id)
  end

  defp row_value(row, key) when is_map(row), do: Map.get(row, key)
  defp row_value(_row, _key), do: nil

  defp present_value?(nil), do: false
  defp present_value?(""), do: false
  defp present_value?(value) when is_binary(value), do: String.trim(value) != ""
  defp present_value?(_value), do: true

  defp resolve_implementer(payload, audit) do
    with {:ok, implementer_id} <- parse_optional_integer(payload["implementerId"]) do
      case {implementer_id, present_string(payload["newImplementer"])} do
        {nil, nil} ->
          {:ok, nil}

        {nil, name} ->
          case CbcData.ReferenceData.create(
                 CbcData.ReferenceData.Implementer,
                 %{first_name: name},
                 audit
               ) do
            {:ok, implementer} -> {:ok, implementer.id}
            error -> error
          end

        {id, _name} ->
          {:ok, id}
      end
    end
  end

  defp resolve_rearing_entity(payload, audit) do
    with {:ok, entity_id} <- parse_optional_integer(payload["rearingEntityId"]) do
      case {entity_id, present_string(payload["newRearingEntity"])} do
        {nil, nil} ->
          {:ok, nil}

        {nil, name} ->
          case CbcData.ReferenceData.create(
                 CbcData.ReferenceData.RearingEntity,
                 %{entity_name: name},
                 audit
               ) do
            {:ok, entity} -> {:ok, entity.id}
            error -> error
          end

        {id, _name} ->
          {:ok, id}
      end
    end
  end

  defp parse_optional_date(nil), do: {:ok, nil}
  defp parse_optional_date(""), do: {:ok, nil}
  defp parse_optional_date(value), do: parse_required_date(value)

  defp parse_optional_float(nil), do: {:ok, nil}
  defp parse_optional_float(""), do: {:ok, nil}
  defp parse_optional_float(value) when is_float(value), do: {:ok, value}
  defp parse_optional_float(value) when is_integer(value), do: {:ok, value * 1.0}

  defp parse_optional_float(value) when is_binary(value) do
    case Float.parse(String.trim(value)) do
      {number, ""} -> {:ok, number}
      _ -> {:error, :invalid_number}
    end
  end

  defp parse_optional_float(_value), do: {:error, :invalid_number}

  defp site_point(nil, nil), do: {:ok, nil}

  defp site_point(latitude, longitude)
       when is_float(latitude) and is_float(longitude) and
              latitude >= -90 and latitude <= 90 and
              longitude >= -180 and longitude <= 180 do
    {:ok, %Geo.Point{coordinates: {longitude, latitude}, srid: 4326}}
  end

  defp site_point(_latitude, _longitude), do: {:error, :invalid_coordinates}

  defp save_site_record(nil, site_attrs, location_name, point, audit, conn) do
    with {:ok, location} <-
           CbcData.Geography.create_location(
             %{name: location_name, coordinates: point},
             audit
           ),
         {:ok, site} <-
           CbcData.Geography.create_site(
             Map.put(site_attrs, :location_id, location.id),
             audit
           ) do
      conn
      |> put_status(:ok)
      |> json(%{status: "success", id: to_string(site.id)})
    else
      {:error, changeset} -> form_error(conn, "Could not save site", changeset)
    end
  end

  defp save_site_record(site_id, site_attrs, location_name, point, audit, conn) do
    case CbcData.Repo.get(CbcData.ReferenceData.Site, site_id) do
      nil ->
        form_error(conn, "Could not save site", :site_not_found)

      site ->
        site = CbcData.Repo.preload(site, :location)

        location_attrs =
          %{name: location_name}
          |> maybe_put(:coordinates, point)

        with {:ok, location} <- upsert_location(site.location, location_attrs, audit),
             {:ok, updated} <-
               CbcData.Geography.update_site(
                 site,
                 Map.put(site_attrs, :location_id, location.id),
                 audit
               ) do
          conn
          |> put_status(:ok)
          |> json(%{status: "success", id: to_string(updated.id)})
        else
          {:error, changeset} -> form_error(conn, "Could not save site", changeset)
        end
    end
  end

  defp upsert_location(nil, attrs, audit) do
    CbcData.Geography.create_location(attrs, audit)
  end

  defp upsert_location(location, attrs, audit) do
    CbcData.Geography.update_location(location, attrs, audit)
  end

  defp maybe_put(map, _key, nil), do: map
  defp maybe_put(map, key, value), do: Map.put(map, key, value)

  def sites(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def contact(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def publish(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def surveys(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def uploadpage(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def index(conn, _params) do
    render(conn, :home,
      layout: false,
      oauth_google_url: "/auth/google",
      js_file: conn.private[:javascript]
    )
  end

  def upload_csv(conn, params) do
    MongoDBClient.insert_many_documents("Surveys", Map.delete(params, "_csrf_token"))
    # Expected: the _id of the new document.
    |> IO.inspect(label: "Documents stored with ID")

    conn
    |> put_status(:ok)
    |> render(:upload_success,
      layout: false,
      js_file: "csvupload",
      extra_prepend: "The CSV file has been successfully uploaded"
    )
  end

  def csvupload(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def continents(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def help(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def records(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def countries(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def combined(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end

  def implementers(conn, _params) do
    # This skips the "app" layout (and in fact, that layout has been removed from the layouts folder)
    render(conn, :home, layout: false, js_file: conn.private[:javascript])
  end
end
