defmodule FluffyWeb.MongoDBController do
  require Logger
  use FluffyWeb, :controller

  alias CbcData.Compat
  alias CbcData.Files
  alias FluffyWeb.ControllerHelpers
  alias WaterWeeds.DataNormalizer

  # Collections recognised by FluffyWeb. The module name is retained for route
  # compatibility; all data access is now SQL-backed.
  @allowed_collections ~w(
    Surveys SurveyWeedAgent Sites SiteInspections SiteInspectionWeeds Locations
    Districts Regions Continents Countries Implementers Programs WeedNames Users
    ControlAgents SurveyControlAgents WHMCounter WHMeasurements WHMeasurementsReadings BAR
  )

  @private_collections ~w(Users Implementers WHMCounter)

  @csv_identities %{
    "Surveys" => ["surveyId"],
    "SurveyWeedAgent" => ["swaid"],
    "SiteInspections" => ["siteInspectionId"],
    "SiteInspectionWeeds" => ["siteInspectionWeedId"],
    "Locations" => ["locationId"],
    "Sites" => ["siteId"],
    "Districts" => ["districtId"],
    "Regions" => ["regionId"],
    "Continents" => ["continentId"],
    "Countries" => ["countryId", "continentId"],
    "Implementers" => ["implementerId"],
    "WeedNames" => ["weedId"],
    "ControlAgents" => ["controlAgentId"],
    "SurveyControlAgents" => ["id"],
    "WHMeasurements" => ["whmid"],
    "WHMeasurementsReadings" => ["whmid", "plantNumber"],
    "BAR" => ["barId"]
  }

  @protected_fields ~w(
    _id id collection
    userLogin
    approved approved_by approved_at
    created_at updated_at updated_by
    date_dt geospatialCoordinates
    photos publications
  )

  @collection_listing_paths %{
    "Countries" => "/records/countries",
    "Continents" => "/records/continents",
    "Locations" => "/records/locations",
    "Sites" => "/records/sites",
    "Surveys" => "/surveys",
    "Implementers" => "/records/implementers"
  }

  defp validate_collection_access(conn, collection) do
    cond do
      collection not in @allowed_collections ->
        {:error, :invalid_collection}

      collection in @private_collections and get_session(conn, :role) != "admin" ->
        {:error, :forbidden}

      true ->
        :ok
    end
  end

  defp collection_access_error(conn, :invalid_collection) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Invalid collection"})
  end

  defp collection_access_error(conn, :forbidden) do
    conn
    |> put_status(:forbidden)
    |> json(%{error: "You are not authorized to access this collection"})
  end

  @spec all(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def all(conn, %{"collection" => collection}) do
    case validate_collection_access(conn, collection) do
      :ok ->
        conn
        |> put_status(:ok)
        |> json(%{
          isAdmin: get_session(conn, :role) == "admin",
          documents: Compat.list(collection)
        })

      {:error, reason} ->
        collection_access_error(conn, reason)
    end
  end

  def all(conn, _params) do
    conn
    |> put_status(:bad_request)
    |> json(%{error: "Missing collection parameter"})
  end

  def fetch_documents(conn, %{"db_name" => collection}) do
    all(conn, %{"collection" => collection})
  end

  def search(conn, %{"search" => search_text} = params) do
    collection = Map.get(params, "collection", "Surveys")

    case validate_collection_access(conn, collection) do
      :ok ->
        conn
        |> put_status(:ok)
        |> json(%{
          isAdmin: get_session(conn, :role) == "admin",
          documents: Compat.search(collection, search_text)
        })

      {:error, reason} ->
        collection_access_error(conn, reason)
    end
  end

  def show(conn, %{"id" => id, "collection" => collection}) do
    collection = collection || "Surveys"

    case validate_collection_access(conn, collection) do
      :ok ->
        case Compat.get(collection, id) do
          {:ok, document} -> json(conn, normalize_document_id(document))
          :error -> conn |> put_status(:not_found) |> json(%{error: "Document not found"})
        end

      {:error, reason} ->
        collection_access_error(conn, reason)
    end
  end

  def show_html(conn, %{"id" => id} = params) do
    collection = Map.get(params, "collection", "Surveys")

    case validate_collection_access(conn, collection) do
      :ok -> show_sql_html(conn, id, params, collection)
      {:error, reason} -> collection_access_error(conn, reason)
    end
  end

  defp show_sql_html(conn, id, params, collection) do
    back_url = collection_return_url(collection, params)

    case Compat.get(collection, id) do
      {:ok, document} ->
        profile = get_session(conn, :profile)
        oauth_url = "/auth/google"
        can_edit = sql_can_edit?(conn, collection, document)
        editing = params["edit"] == "true"

        redirect_path =
          conn.request_path <>
            if conn.query_string != "" do
              "?" <> conn.query_string
            else
              ""
            end

        show_path =
          "/documents/#{id}?collection=#{URI.encode_www_form(collection)}" <>
            if(back_url, do: "&return=" <> URI.encode_www_form(back_url), else: "")

        conn = maybe_store_redirect_path(conn, redirect_path)

        cond do
          editing and not can_edit ->
            conn
            |> put_status(:forbidden)
            |> put_flash(:error, "You are not authorised to edit this document.")
            |> redirect(to: show_path)

          editing ->
            render(conn, :edit,
              document: sql_edit_document(document),
              document_id: id,
              collection: collection,
              profile: profile,
              oauth_url: oauth_url,
              can_edit: true,
              sql_edit: true,
              back_url: back_url
            )

          true ->
            render(conn, :show,
              document: normalize_document_id(document),
              document_id: id,
              collection: collection,
              profile: profile,
              oauth_url: oauth_url,
              can_edit: can_edit,
              back_url: back_url
            )
        end

      :error ->
        conn
        |> put_flash(:error, "Document not found")
        |> redirect(to: back_url || "/records")
    end
  end

  defp sql_can_edit?(conn, "Surveys", document) do
    role = get_session(conn, :role)
    profile = get_session(conn, :profile)
    email = profile && Map.get(profile, :email)

    role == "admin" or
      (not is_nil(email) and email == Map.get(document, "userLogin"))
  end

  defp sql_can_edit?(_conn, _collection, _document), do: false

  defp sql_edit_document(document) do
    %{
      "id" => document["id"],
      "date" => document["date"],
      "surveyType" => document["surveyType"],
      "weather" => document["weather"],
      "notes" => document["notes"],
      "percentCover" => document["percentCover"]
    }
  end

  defp update_sql_document(conn, %{"id" => id, "collection" => "Surveys"} = params) do
    case fetch_sql_survey(id) do
      nil ->
        conn
        |> put_flash(:error, "Document not found.")
        |> redirect(to: "/records")

      survey ->
        if sql_survey_owner?(conn, survey) do
          audit = sql_audit(conn)
          back_url = collection_return_url("Surveys", params)

          show_path =
            "/documents/#{id}?collection=Surveys" <>
              if(back_url, do: "&return=" <> URI.encode_www_form(back_url), else: "")

          edit_path = show_path <> "&edit=true"

          with {:ok, attrs} <- sql_survey_attrs(params, conn),
               {:ok, photos, publications} <- prepare_survey_attachments(params),
               {:ok, stored_photos} <- store_sql_uploads(photos, "photo", audit),
               {:ok, stored_publications} <-
                 store_sql_uploads(publications, "publication", audit),
               {:ok, updated} <- CbcData.Surveys.update_site_survey(survey, attrs, audit),
               :ok <- update_sql_coverage(updated, params["percentCover"], audit),
               {:ok, _} <-
                 CbcData.Files.append_attachments(
                   %{site_survey_id: updated.id},
                   stored_photos,
                   "photo",
                   audit
                 ),
               {:ok, _} <-
                 CbcData.Files.append_attachments(
                   %{site_survey_id: updated.id},
                   stored_publications,
                   "publication",
                   audit
                 ) do
            conn
            |> put_flash(:info, "Document updated successfully. It is awaiting re-approval.")
            |> redirect(to: show_path)
          else
            {:error, %Ecto.Changeset{} = changeset} ->
              Logger.warning("Invalid SQL document edit: #{inspect(changeset.errors)}")

              conn
              |> put_flash(
                :error,
                "Invalid field value or attachment. Please check your changes."
              )
              |> redirect(to: edit_path)

            {:error, reason} ->
              Logger.warning("Invalid SQL document edit: #{inspect(reason)}")

              conn
              |> put_flash(
                :error,
                "Invalid field value or attachment. Please check your changes."
              )
              |> redirect(to: edit_path)
          end
        else
          conn
          |> put_status(:forbidden)
          |> put_flash(:error, "You are not authorised to edit this document.")
          |> redirect(to: "/documents/#{id}?collection=Surveys")
        end
    end
  end

  defp update_sql_document(conn, _params) do
    conn
    |> put_flash(:error, "Editing is only supported for surveys.")
    |> redirect(to: "/records")
  end

  defp delete_sql_document(conn, %{"id" => id, "collection" => "Surveys"} = params) do
    back_url = collection_return_url("Surveys", params)
    show_path = "/documents/#{id}?collection=Surveys"

    case fetch_sql_survey(id) do
      nil ->
        conn
        |> put_flash(:error, "Document not found.")
        |> redirect(to: back_url || "/records")

      survey ->
        if sql_survey_owner?(conn, survey) do
          case CbcData.Surveys.delete_site_survey(survey, sql_audit(conn)) do
            {:ok, _survey} ->
              conn
              |> put_flash(:info, "Document deleted successfully.")
              |> redirect(to: back_url || "/records")

            {:error, _reason} ->
              conn
              |> put_flash(:error, "Failed to delete document.")
              |> redirect(to: show_path)
          end
        else
          conn
          |> put_status(:forbidden)
          |> put_flash(:error, "You are not authorised to delete this document.")
          |> redirect(to: show_path)
        end
    end
  end

  defp delete_sql_document(conn, _params) do
    conn
    |> put_flash(:error, "Deleting is only supported for surveys.")
    |> redirect(to: "/records")
  end

  defp fetch_sql_survey(id) do
    case Integer.parse(to_string(id)) do
      {survey_id, ""} -> CbcData.Repo.get(CbcData.Surveys.SiteSurvey, survey_id)
      _ -> nil
    end
  end

  defp sql_survey_owner?(conn, survey) do
    role = get_session(conn, :role)
    profile = get_session(conn, :profile)
    email = profile && Map.get(profile, :email)

    role == "admin" or
      (not is_nil(email) and not is_nil(survey.created_by) and email == survey.created_by)
  end

  defp sql_audit(conn) do
    profile = get_session(conn, :profile)
    email = profile && Map.get(profile, :email)
    %{source: "web", actor_email: email}
  end

  defp sql_survey_attrs(params, conn) do
    date_value = params["date"]
    year_value = params["year"]
    actor = get_session(conn, :profile) |> then(&(&1 && Map.get(&1, :email)))

    cond do
      is_binary(date_value) and String.trim(date_value) != "" ->
        case ControllerHelpers.parse_date_string(date_value) do
          %Date{} = date ->
            {:ok,
             %{
               surveyed_on: date,
               survey_year: date.year,
               date_precision: "exact",
               survey_type: blank_to_nil(params["surveyType"]),
               weather: blank_to_nil(params["weather"]),
               notes: blank_to_nil(params["notes"]),
               updated_by: actor
             }}

          _ ->
            {:error, :invalid_date}
        end

      is_binary(year_value) and String.trim(year_value) != "" ->
        with {year, ""} <- Integer.parse(String.trim(year_value)),
             {:ok, date} <- Date.new(year, 1, 1) do
          {:ok,
           %{
             surveyed_on: date,
             survey_year: year,
             date_precision: "year",
             survey_type: blank_to_nil(params["surveyType"]),
             weather: blank_to_nil(params["weather"]),
             notes: blank_to_nil(params["notes"]),
             updated_by: actor
           }}
        else
          _ -> {:error, :invalid_year}
        end

      true ->
        {:error, :date_or_year_required}
    end
  end

  defp update_sql_coverage(_survey, nil, _audit), do: :ok
  defp update_sql_coverage(_survey, "", _audit), do: :ok

  defp update_sql_coverage(survey, value, audit) when is_binary(value) do
    value = String.trim(value)

    attrs =
      case Float.parse(value) do
        {number, ""} ->
          %{percentage_cover: Decimal.from_float(number), raw_value: nil}

        _ ->
          %{percentage_cover: nil, raw_value: value}
      end

    CbcData.Surveys.update_survey_coverage(survey, attrs, audit)
  end

  defp update_sql_coverage(_survey, _value, _audit), do: :ok

  defp store_sql_uploads(uploads, kind, audit) do
    uploads
    |> Enum.reduce_while({:ok, []}, fn upload, {:ok, acc} ->
      with {:ok, binary} <- File.read(upload.path),
           {:ok, file} <-
             CbcData.Files.store(binary, upload.filename,
               kind: kind,
               content_type: upload.content_type,
               audit: audit
             ) do
        {:cont, {:ok, [%{file: file} | acc]}}
      else
        {:error, reason} -> {:halt, {:error, reason}}
      end
    end)
    |> case do
      {:ok, attachments} -> {:ok, Enum.reverse(attachments)}
      error -> error
    end
  end

  defp blank_to_nil(value) when is_binary(value) do
    case String.trim(value) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp blank_to_nil(value), do: value

  defp maybe_store_redirect_path(conn, path) do
    if is_nil(get_session(conn, :profile)) do
      put_session(conn, :redirect_after_login, path)
    else
      conn
    end
  end

  def get_image(conn, %{"id" => id}), do: send_stored_file(conn, id, "photo")
  def get_publication(conn, %{"id" => id}), do: send_stored_file(conn, id, "publication")

  defp send_stored_file(conn, id, expected_kind) do
    case Files.get(id) do
      %Files.StoredFile{kind: ^expected_kind} = file ->
        case Files.read(file) do
          {:ok, contents} ->
            conn
            |> put_resp_content_type(file.content_type || fallback_content_type(expected_kind))
            |> maybe_put_disposition(file, expected_kind)
            |> send_resp(200, contents)

          {:error, _reason} ->
            send_resp(conn, 404, "File not found")
        end

      _ ->
        send_resp(conn, 404, "File not found")
    end
  end

  defp fallback_content_type("photo"), do: "application/octet-stream"
  defp fallback_content_type("publication"), do: "application/pdf"

  defp maybe_put_disposition(conn, _file, "photo"), do: conn

  defp maybe_put_disposition(conn, file, "publication") do
    put_resp_header(conn, "content-disposition", ~s(inline; filename="#{file.filename}"))
  end

  @spec upload_csv(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def upload_csv(conn, %{"file" => %Plug.Upload{path: file_path}, "collection" => collection}) do
    conn = fetch_session(conn)
    profile = get_session(conn, :profile)
    email = profile && Map.get(profile, :email)

    cond do
      collection not in @allowed_collections ->
        conn |> put_status(:unprocessable_entity) |> json(%{error: "Invalid collection"})

      collection in @private_collections and get_session(conn, :role) != "admin" ->
        collection_access_error(conn, :forbidden)

      is_nil(email) ->
        conn |> put_status(:unauthorized) |> json(%{error: "User not authenticated"})

      not CbcData.CSV.supported?(collection) ->
        conn
        |> put_status(:unprocessable_entity)
        |> json(%{
          error: "CSV upload is not available for #{collection}.",
          message: "Supported SQL collections: #{Enum.join(CbcData.CSV.supported(), ", ")}"
        })

      true ->
        process_sql_csv_upload(conn, file_path, collection, email)
    end
  end

  defp process_sql_csv_upload(conn, file_path, collection, email) do
    cond do
      File.stat!(file_path).size == 0 ->
        conn
        |> put_status(:bad_request)
        |> render("upload_empty.html", message: "CSV file is empty", collection: collection)

      true ->
        identity_fields = Map.fetch!(@csv_identities, collection)

        documents =
          file_path
          |> File.stream!()
          |> CSV.decode(separator: ?,, headers: true)
          |> Enum.flat_map(fn
            {:ok, row} ->
              [
                row
                |> ControllerHelpers.normalize_keys()
                |> Map.drop(@protected_fields -- identity_fields)
                |> ControllerHelpers.add_date_dt()
              ]

            {:error, reason} ->
              Logger.warning("Skipping invalid CSV row: #{inspect(reason)}")
              []
          end)

        cond do
          documents == [] ->
            conn |> put_status(:bad_request) |> json(%{error: "No valid data found in CSV"})

          true ->
            with :ok <- validate_csv_identities(documents, identity_fields),
                 :ok <- validate_unique_csv_identities(documents, identity_fields),
                 {:ok, normalized_documents} <- normalize_csv_documents(documents, collection),
                 {:ok, counts} <-
                   CbcData.CSV.import(collection, normalized_documents, %{
                     source: "import",
                     actor_email: email
                   }) do
              processed_count = counts.inserted + counts.updated + counts.unchanged

              conn
              |> put_status(:created)
              |> render("upload_success.html",
                message: "Upload successful",
                collection: collection,
                processed_count: processed_count
              )
            else
              {:error, missing_fields} when is_list(missing_fields) ->
                conn
                |> put_status(:unprocessable_entity)
                |> json(%{error: "CSV identifiers are missing", missing_fields: missing_fields})

              {:error, {:duplicate_csv_identities, identities}} ->
                conn
                |> put_status(:unprocessable_entity)
                |> json(%{
                  error: "Duplicate identities found in CSV",
                  duplicate_identities: identities
                })

              {:error, {:row_error, row, reason}} ->
                conn
                |> put_status(:unprocessable_entity)
                |> json(%{
                  error: "Failed to import CSV row",
                  row: row,
                  reason: error_reason(reason)
                })

              {:error, reason} ->
                conn
                |> put_status(:unprocessable_entity)
                |> json(%{error: "Failed to import CSV", reason: error_reason(reason)})
            end
        end
    end
  end

  defp error_reason(%Ecto.Changeset{} = changeset), do: inspect(changeset.errors)
  defp error_reason(reason), do: inspect(reason)

  defp validate_csv_identities(documents, identity_fields) do
    missing_fields =
      documents
      |> Enum.flat_map(fn document ->
        Enum.filter(identity_fields, fn field ->
          value = Map.get(document, field)

          is_nil(value) or (is_binary(value) and String.trim(value) == "")
        end)
      end)
      |> Enum.uniq()

    case missing_fields do
      [] -> :ok
      fields -> {:error, fields}
    end
  end

  defp validate_unique_csv_identities(documents, identity_fields) do
    duplicates =
      documents
      |> Enum.group_by(&Map.take(&1, identity_fields))
      |> Enum.filter(fn {_identity, rows} -> length(rows) > 1 end)
      |> Enum.map(fn {identity, _rows} -> identity end)

    case duplicates do
      [] -> :ok
      identities -> {:error, {:duplicate_csv_identities, identities}}
    end
  end

  defp normalize_csv_documents(documents, collection) do
    documents
    |> Enum.with_index(2)
    |> Enum.reduce_while({:ok, []}, fn {document, row_number}, {:ok, acc} ->
      case DataNormalizer.normalize_ids(document, collection) do
        {:ok, normalized} ->
          {:cont, {:ok, [normalized | acc]}}

        {:error, {field, reason}} ->
          {:halt, {:error, {:invalid_id, row_number, field, reason}}}
      end
    end)
    |> case do
      {:ok, normalized_documents} -> {:ok, Enum.reverse(normalized_documents)}
      error -> error
    end
  end

  defp prepare_survey_attachments(params) do
    photos = uploaded_files(Map.get(params, "photos"))
    publications = uploaded_files(Map.get(params, "publications"))

    with :ok <- validate_uploads(photos, :photo),
         :ok <- validate_uploads(publications, :publication) do
      {:ok, photos, publications}
    end
  end

  defp uploaded_files(nil), do: []
  defp uploaded_files(%Plug.Upload{} = upload), do: [upload]
  defp uploaded_files(uploads) when is_list(uploads), do: uploads
  defp uploaded_files(uploads) when is_map(uploads), do: Map.values(uploads)
  defp uploaded_files(_), do: []

  defp validate_uploads(uploads, type) do
    Enum.reduce_while(uploads, :ok, fn
      %Plug.Upload{} = upload, :ok ->
        case validate_upload(upload, type) do
          :ok -> {:cont, :ok}
          {:error, reason} -> {:halt, {:error, reason}}
        end

      _, :ok ->
        {:halt, {:error, :invalid_upload}}
    end)
  end

  defp validate_upload(%Plug.Upload{} = upload, type) do
    allowed_types =
      case type do
        :photo -> ["image/jpeg", "image/png", "image/gif", "image/webp"]
        :publication -> ["application/pdf"]
      end

    with true <- upload.content_type in allowed_types,
         {:ok, %{size: size}} <- File.stat(upload.path),
         true <- size > 0,
         {:ok, file} <- File.open(upload.path, [:read, :binary]) do
      header = IO.binread(file, 16)
      File.close(file)

      if valid_file_signature?(header, type) do
        :ok
      else
        {:error, :invalid_file_content}
      end
    else
      false -> {:error, :invalid_file_type_or_size}
      {:error, reason} -> {:error, reason}
    end
  end

  defp valid_file_signature?(<<"%PDF-", _::binary>>, :publication), do: true
  defp valid_file_signature?(<<0xFF, 0xD8, 0xFF, _::binary>>, :photo), do: true
  defp valid_file_signature?(<<0x89, "PNG", 13, 10, 26, 10, _::binary>>, :photo), do: true
  defp valid_file_signature?(<<"GIF87a", _::binary>>, :photo), do: true
  defp valid_file_signature?(<<"GIF89a", _::binary>>, :photo), do: true

  defp valid_file_signature?(<<"RIFF", _size::binary-size(4), "WEBP", _::binary>>, :photo),
    do: true

  defp valid_file_signature?(_, _), do: false

  def delete_document(conn, params), do: delete_sql_document(conn, params)

  def update_document(conn, params), do: update_sql_document(conn, params)

  def approve(conn, %{"id" => id} = params) do
    role = get_session(conn, :role) || "user"
    profile = get_session(conn, :profile)
    admin_email = profile && Map.get(profile, :email)
    collection = Map.get(params, "collection", "Surveys")

    cond do
      collection != "Surveys" ->
        conn
        |> put_status(:bad_request)
        |> json(%{error: "Approval is not supported for this collection yet"})

      role != "admin" or is_nil(admin_email) ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "Only admins can approve documents"})

      true ->
        case Compat.approve_survey(id, admin_email) do
          {:ok, survey} ->
            conn
            |> put_status(:ok)
            |> json(%{
              message: "Document approved successfully",
              document: Compat.site_survey_summary(survey)
            })

          {:error, _reason} ->
            conn
            |> put_status(:unprocessable_entity)
            |> json(%{error: "Failed to approve document"})
        end
    end
  end

  def unapproved(conn, _params) do
    conn |> put_status(:ok) |> json(%{documents: Compat.list("Surveys", approved: false)})
  end

  def approved(conn, _params) do
    conn |> put_status(:ok) |> json(%{documents: Compat.list("Surveys", approved: true)})
  end

  @spec export_search_csv(Plug.Conn.t(), map()) :: Plug.Conn.t()
  def export_search_csv(conn, params) do
    search = Map.get(params, "search", "")
    collection = Map.get(params, "collection", "Surveys")

    case validate_collection_access(conn, collection) do
      :ok ->
        csv = ControllerHelpers.documents_to_csv(Compat.search(collection, search))
        filename = collection |> String.downcase() |> Kernel.<>(".csv")

        conn
        |> put_resp_content_type("text/csv")
        |> put_resp_header("content-disposition", ~s(attachment; filename="#{filename}"))
        |> send_resp(200, csv)

      {:error, reason} ->
        collection_access_error(conn, reason)
    end
  end

  def to_rhodes(conn, _params) do
    redirect(conn, external: "https://www.ru.ac.za/centreforbiologicalcontrol/")
  end

  def to_calendar(conn, _params) do
    redirect(conn,
      external:
        "https://calendar.google.com/calendar/embed?src=phelokazidube%40gmail.com&ctz=Africa%2FJohannesburg"
    )
  end

  def to_annual_reports(conn, _params) do
    redirect(conn,
      external: "https://www.ru.ac.za/centreforbiologicalcontrol/resources/annualreports"
    )
  end

  def to_publications(conn, _params) do
    redirect(conn,
      external: "https://www.ru.ac.za/centreforbiologicalcontrol/resources/publications"
    )
  end

  def to_news(conn, _params) do
    redirect(conn,
      external: "https://www.ru.ac.za/centreforbiologicalcontrol/latestnews"
    )
  end

  def to_facebook(conn, _params) do
    redirect(conn, external: "https://www.facebook.com/RhodesUniCBC")
  end

  def to_linkedin(conn, _params) do
    redirect(conn, external: "https://www.linkedin.com/company/centre-for-biological-control")
  end

  def to_instagram(conn, _params) do
    redirect(conn, external: "https://www.instagram.com/rhodesunicbc")
  end

  def to_x(conn, _params) do
    redirect(conn, external: "https://x.com/RhodesUniCBC")
  end

  defp collection_return_url(collection, %{"return" => return_url})
       when is_binary(return_url) do
    uri = URI.parse(return_url)
    expected_path = Map.get(@collection_listing_paths, collection)

    if expected_path && uri.path == expected_path && is_nil(uri.scheme) &&
         is_nil(uri.host) && is_nil(uri.fragment) do
      return_url
    else
      nil
    end
  end

  defp collection_return_url(_, _), do: nil

  defp normalize_document_id(document) do
    id = document["id"] || document["_id"]

    document
    |> Map.put("id", id)
    |> Map.delete("_id")
  end
end
