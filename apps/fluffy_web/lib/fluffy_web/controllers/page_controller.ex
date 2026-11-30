defmodule FluffyWeb.PageController do
  require Logger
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
