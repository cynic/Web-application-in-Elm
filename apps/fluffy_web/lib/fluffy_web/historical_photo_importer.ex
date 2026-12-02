defmodule FluffyWeb.HistoricalPhotoImporter do
  @moduledoc """
  Downloads *only* explicitly hyperlinked historical CBC photographs into GridFS.
  The workbook's old Windows paths are retained as source metadata and never
  resolved by filename guessing. Existing GridFS associations are reused.
  """
  require Logger
  alias CbcData.Files
  alias CbcData.Files.{Attachment, StoredFile}
  alias CbcData.Repo
  alias CbcData.Surveys
  alias FluffyWeb.DriveAuth
  alias WaterWeeds.Migration.Workbook
  alias WaterWeeds.MongoDBClient

  @image_types ["image/jpeg", "image/png", "image/gif", "image/webp"]
  @collection "SurveyImages"

  def run(workbook_path, credential_id, admin_email) do
    with {:ok, source_records} <-
           Workbook.prepare_documents(workbook_path, "SurveyImages", @collection) do
      available = Enum.filter(source_records, &valid_link?/1)

      counts = %{
        linked_records: length(available),
        imported: 0,
        reused: 0,
        failed: 0,
        unresolved: length(source_records) - length(available),
        errors: []
      }

      result =
        Enum.reduce(available, {counts, %{}}, fn record, {counts, cache} ->
          case migrate_one(record, credential_id, admin_email, cache) do
            {:ok, outcome, cache} ->
              {Map.update!(counts, outcome, &(&1 + 1)), cache}

            {:error, code, cache} ->
              label = record["surveyImageId"]

              Logger.warning(
                "Historical survey image #{inspect(label)} could not be migrated: #{inspect(code)}"
              )

              updated =
                counts
                |> Map.update!(:failed, &(&1 + 1))
                |> Map.update!(:errors, &[%{surveyImageId: label, reason: code} | &1])

              {updated, cache}
          end
        end)
        |> elem(0)

      {:ok, Map.update!(result, :errors, &Enum.reverse/1)}
    end
  end

  defp valid_link?(record) do
    match?({:ok, _}, Workbook.drive_file_id(record["driveUrl"]))
  end

  @doc """
  SQL/disk version of the historical photo import.

  Drive HTTP calls and tokens can be injected for tests via `:http_get` and
  `:access_token` options.
  """
  def run_sql(workbook_path, credential_id, admin_email, opts \\ []) do
    with {:ok, token} <-
           access_token(Keyword.get(opts, :access_token), credential_id, admin_email),
         {:ok, source_records} <-
           Workbook.prepare_documents(workbook_path, @collection, @collection) do
      run_sql_records(
        source_records,
        token,
        opts
        |> Keyword.put(:http_get, Keyword.get(opts, :http_get, &Req.get/2))
        |> Keyword.put(:audit, %{source: "etl", actor_email: admin_email})
      )
    end
  end

  @doc """
  SQL/disk photo import from already-parsed SurveyImages source records.
  Used by tests to avoid reading a workbook.
  """
  def run_sql_records(source_records, token, opts \\ []) do
    http_get = Keyword.get(opts, :http_get, &Req.get/2)
    audit = Keyword.get(opts, :audit, %{source: "etl"})
    available = Enum.filter(source_records, &valid_link?/1)

    duplicate_ids =
      source_records
      |> Enum.map(&to_string(&1["surveyImageId"]))
      |> Enum.frequencies()
      |> Enum.filter(fn {_id, count} -> count > 1 end)
      |> Enum.map(fn {id, _count} -> id end)
      |> MapSet.new()

    counts = %{
      linked_records: length(available),
      imported: 0,
      reused: 0,
      failed: 0,
      unresolved: length(source_records) - length(available),
      errors: []
    }

    result =
      Enum.reduce(available, counts, fn record, counts ->
        case migrate_sql_one(record, token, http_get, audit, duplicate_ids) do
          {:ok, outcome} ->
            Map.update!(counts, outcome, &(&1 + 1))

          {:error, reason} ->
            label = record["surveyImageId"]

            Logger.warning(
              "Historical survey image #{inspect(label)} could not be migrated: #{inspect(reason)}"
            )

            counts
            |> Map.update!(:failed, &(&1 + 1))
            |> Map.update!(:errors, &[%{surveyImageId: label, reason: reason} | &1])
        end
      end)

    {:ok, Map.update!(result, :errors, &Enum.reverse/1)}
  end

  defp access_token(token, _credential_id, _email) when is_binary(token), do: {:ok, token}

  defp access_token(nil, credential_id, email) do
    DriveAuth.access_token(credential_id, email)
  end

  defp migrate_sql_one(record, token, http_get, audit, duplicate_ids) do
    survey_image_id = to_string(record["surveyImageId"])

    with {:ok, drive_file_id} <- Workbook.drive_file_id(record["driveUrl"]),
         :ok <- reject_duplicate_source(survey_image_id, duplicate_ids),
         {:ok, survey} <- find_survey(record["surveyId"]),
         {:ok, file, outcome} <- ensure_file(record, drive_file_id, token, http_get, audit),
         :ok <- attach_photo(survey, file, record, audit) do
      {:ok, outcome}
    end
  end

  defp reject_duplicate_source(id, duplicate_ids) do
    if MapSet.member?(duplicate_ids, id), do: {:error, :duplicate_source_record}, else: :ok
  end

  defp find_survey(nil), do: {:error, :missing_survey_id}

  defp find_survey(survey_id) do
    case Repo.get_by(Surveys.SiteSurvey, legacy_survey_id: to_string(survey_id)) do
      nil -> {:error, :unknown_survey}
      survey -> {:ok, survey}
    end
  end

  defp ensure_file(record, drive_file_id, token, http_get, audit) do
    case Files.get_by_drive_file_id(drive_file_id) do
      %StoredFile{} = file ->
        {:ok, file, :reused}

      nil ->
        with {:ok, info} <- fetch_info(drive_file_id, token, http_get),
             {:ok, contents} <- download_file(drive_file_id, token, http_get) do
          caption =
            "Survey #{record["surveyId"]} image #{record["hlImageNumber"]}"

          source_path = blank(record["hlImage"])

          case Files.store(contents, info["name"] || drive_file_id,
                 kind: "photo",
                 content_type: info["mimeType"],
                 caption: caption,
                 source_path: source_path,
                 drive_file_id: drive_file_id,
                 audit: audit
               ) do
            {:ok, file} -> {:ok, file, :imported}
            {:error, reason} -> {:error, reason}
          end
        end
    end
  end

  defp fetch_info(file_id, token, http_get) do
    case http_get.("https://www.googleapis.com/drive/v3/files/" <> file_id,
           auth: {:bearer, token},
           params: [
             fields: "id,name,mimeType,capabilities(canDownload)",
             supportsAllDrives: "true"
           ],
           retry: false
         ) do
      {:ok, %{status: 200, body: info}} ->
        cond do
          get_in(info, ["capabilities", "canDownload"]) != true ->
            {:error, :not_downloadable_or_unsupported_image}

          info["mimeType"] in @image_types ->
            {:ok, info}

          true ->
            {:error, :not_downloadable_or_unsupported_image}
        end

      {:ok, %{status: 401}} ->
        {:error, :authorization_expired}

      {:ok, %{status: 403}} ->
        {:error, :access_denied}

      {:ok, %{status: 404}} ->
        {:error, :not_found}

      {:ok, %{status: status}} ->
        {:error, {:google_http_error, status}}

      {:error, reason} ->
        {:error, reason}

      _ ->
        {:error, :download_failed}
    end
  end

  defp download_file(file_id, token, http_get) do
    case http_get.("https://www.googleapis.com/drive/v3/files/" <> file_id,
           auth: {:bearer, token},
           params: [alt: "media", supportsAllDrives: "true"],
           decode_body: false,
           retry: false
         ) do
      {:ok, %{status: 200, body: body}} when is_binary(body) -> {:ok, body}
      {:ok, %{status: 401}} -> {:error, :authorization_expired}
      {:ok, %{status: 403}} -> {:error, :access_denied}
      {:ok, %{status: 404}} -> {:error, :not_found}
      {:ok, %{status: status}} -> {:error, {:google_http_error, status}}
      {:error, reason} -> {:error, {:network_error, inspect(reason)}}
      _ -> {:error, :download_failed}
    end
  end

  defp attach_photo(survey, file, record, audit) do
    case Repo.get_by(Attachment,
           stored_file_id: file.id,
           site_survey_id: survey.id,
           kind: "photo"
         ) do
      %Attachment{} ->
        :ok

      nil ->
        legacy_number = parse_legacy_number(record["hlImageNumber"])

        with {:ok, attachment} <-
               Files.attach(
                 file,
                 %{site_survey_id: survey.id},
                 "photo",
                 legacy_number || 0,
                 audit
               ) do
          if legacy_number do
            attachment
            |> Ecto.Changeset.change(%{legacy_image_number: legacy_number})
            |> Repo.update()
          end

          :ok
        end
    end
  end

  defp parse_legacy_number(nil), do: nil
  defp parse_legacy_number(value) when is_integer(value), do: value
  defp parse_legacy_number(value) when is_float(value) and value == trunc(value), do: trunc(value)

  defp parse_legacy_number(value) when is_binary(value) do
    case Integer.parse(String.trim(value)) do
      {number, ""} -> number
      _ -> nil
    end
  end

  defp parse_legacy_number(_value), do: nil

  defp blank(nil), do: nil
  defp blank(value) when is_binary(value), do: if(String.trim(value) == "", do: nil, else: value)
  defp blank(value), do: value

  defp migrate_one(source, credential_id, email, cache) do
    {:ok, file_id} = Workbook.drive_file_id(source["driveUrl"])
    key = %{"surveyImageId" => source["surveyImageId"]}

    case MongoDBClient.get_all_documents(@collection, key) do
      [record] ->
        cond do
          present_id?(record["gridfsId"]) ->
            {:ok, :reused, Map.put(cache, file_id, record["gridfsId"])}

          true ->
            with {:ok, gridfs_id, outcome} <- image_id(file_id, cache, credential_id, email),
                 {:ok, _} <-
                   MongoDBClient.update_document_fields(
                     @collection,
                     record["_id"],
                     %{"gridfsId" => gridfs_id, "driveFileId" => file_id}
                   ) do
              {:ok, outcome, Map.put(cache, file_id, gridfs_id)}
            else
              {:error, reason} -> {:error, reason, cache}
              _ -> {:error, :update_failed, cache}
            end
        end

      _ ->
        {:error, :missing_or_duplicate_image_record, cache}
    end
  end

  defp image_id(id, cache, credential_id, email) do
    case Map.get(cache, id) do
      existing when is_binary(existing) ->
        {:ok, existing, :reused}

      _ ->
        # Previous migrations may have stored the file for another survey.
        case Enum.find(
               MongoDBClient.get_all_documents(@collection, %{"driveFileId" => id}),
               &present_id?(&1["gridfsId"])
             ) do
          %{"gridfsId" => existing} -> {:ok, existing, :reused}
          _ -> fetch_and_upload(id, credential_id, email)
        end
    end
  end

  defp fetch_and_upload(file_id, credential_id, email) do
    with {:ok, token} <- DriveAuth.access_token(credential_id, email),
         {:ok, %{status: 200, body: info}} <-
           Req.get("https://www.googleapis.com/drive/v3/files/" <> file_id,
             auth: {:bearer, token},
             params: [
               fields: "id,name,mimeType,capabilities(canDownload)",
               supportsAllDrives: "true"
             ],
             retry: false
           ),
         true <- get_in(info, ["capabilities", "canDownload"]) == true,
         true <- info["mimeType"] in @image_types do
      temporary_download(file_id, info, token)
    else
      {:ok, %{status: 401}} -> {:error, :authorization_expired}
      {:ok, %{status: 403}} -> {:error, :access_denied}
      {:ok, %{status: 404}} -> {:error, :not_found}
      {:ok, %{status: status}} -> {:error, {:google_http_error, status}}
      false -> {:error, :not_downloadable_or_unsupported_image}
      {:error, reason} -> {:error, reason}
      _ -> {:error, :download_failed}
    end
  end

  defp temporary_download(file_id, info, token) do
    directory = Path.join(System.tmp_dir!(), "fluffy_cbc_photos")
    :ok = File.mkdir_p(directory)
    :ok = File.chmod(directory, 0o700)
    path = Path.join(directory, Base.url_encode64(:crypto.strong_rand_bytes(24), padding: false))

    try do
      case Req.get("https://www.googleapis.com/drive/v3/files/" <> file_id,
             auth: {:bearer, token},
             params: [alt: "media", supportsAllDrives: "true"],
             into: File.stream!(path),
             receive_timeout: 120_000,
             retry: false
           ) do
        {:ok, %{status: 200}} ->
          case MongoDBClient.upload_image_from_path(
                 Path.basename(info["name"] || file_id),
                 path,
                 %{
                   content_type: info["mimeType"],
                   origin: "cbc_historical_drive",
                   driveFileId: file_id
                 }
               ) do
            {:ok, mongo_id} -> {:ok, BSON.ObjectId.encode!(mongo_id), :imported}
            {:error, reason} -> {:error, reason}
          end

        {:ok, %{status: 401}} ->
          {:error, :authorization_expired}

        {:ok, %{status: 403}} ->
          {:error, :access_denied}

        {:ok, %{status: 404}} ->
          {:error, :not_found}

        {:ok, %{status: status}} ->
          {:error, {:google_http_error, status}}

        {:error, reason} ->
          {:error, {:network_error, inspect(reason)}}
      end
    rescue
      exception ->
        Logger.error("Historical photo download error: #{Exception.message(exception)}")
        {:error, :download_failed}
    after
      File.rm(path)
    end
  end

  defp present_id?(value) when is_binary(value), do: match?({:ok, _}, BSON.ObjectId.decode(value))
  defp present_id?(%BSON.ObjectId{}), do: true
  defp present_id?(_), do: false
end
