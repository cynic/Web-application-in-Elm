defmodule FluffyWeb.HistoricalPhotoImporter do
  @moduledoc """
  Downloads only explicitly hyperlinked historical CBC photographs into disk
  storage and attaches them to SQL surveys.
  """
  require Logger
  alias CbcData.Files
  alias CbcData.Files.{Attachment, StoredFile}
  alias CbcData.Repo
  alias CbcData.Surveys
  alias FluffyWeb.DriveAuth
  alias WaterWeeds.Migration.Workbook

  @image_types ["image/jpeg", "image/png", "image/gif", "image/webp"]
  @collection "SurveyImages"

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
end
