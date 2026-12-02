defmodule FluffyWeb.SQLCSVUploadTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.ReferenceData.Weed
  alias CbcData.Repo
  alias FluffyWeb.MongoDBController

  test "imports a CSV through the SQL backend", %{conn: conn} do
    path = csv_path("weedId,weedname\n1,Azolla\n2,Salvinia molesta\n")
    conn = session_conn(conn, "import@example.com")

    conn =
      MongoDBController.upload_csv(conn, %{
        "file" => upload(path, "weeds.csv"),
        "collection" => "WeedNames"
      })

    response = html_response(conn, 201)
    assert response =~ "Upload Successful"
    assert response =~ "records processed for <strong>WeedNames</strong>"

    assert Repo.get_by!(Weed, legacy_weed_id: 1).common_name == "Azolla"
    assert Repo.get_by!(Weed, legacy_weed_id: 2).common_name == "Salvinia molesta"
  end

  test "rejects unsupported SQL CSV collections", %{conn: conn} do
    path = csv_path("barId,yearReleased\n1,2020\n")
    conn = session_conn(conn, "import@example.com")

    conn =
      MongoDBController.upload_csv(conn, %{
        "file" => upload(path, "bar.csv"),
        "collection" => "BAR"
      })

    response = json_response(conn, 422)
    assert response["error"] =~ "not available"
  end

  test "rejects duplicate identifiers in a CSV", %{conn: conn} do
    path = csv_path("weedId,weedname\n1,Azolla\n1,Salvinia molesta\n")
    conn = session_conn(conn, "import@example.com")

    conn =
      MongoDBController.upload_csv(conn, %{
        "file" => upload(path, "duplicates.csv"),
        "collection" => "WeedNames"
      })

    assert json_response(conn, 422)["error"] == "Duplicate identities found in CSV"
    assert Repo.aggregate(Weed, :count) == 0
  end

  defp csv_path(contents) do
    path =
      Path.join(
        System.tmp_dir!(),
        "cbc-csv-upload-#{System.unique_integer([:positive])}.csv"
      )

    File.write!(path, contents)
    on_exit(fn -> File.rm(path) end)
    path
  end

  defp upload(path, filename) do
    %Plug.Upload{path: path, filename: filename, content_type: "text/csv"}
  end

  defp session_conn(conn, email) do
    conn
    |> Plug.Test.init_test_session(%{
      role: "user",
      profile: %{email: email, given_name: "Form", picture: ""}
    })
    |> Phoenix.Controller.fetch_flash()
    |> Phoenix.Controller.put_format("html")
    |> Phoenix.Controller.put_view(FluffyWeb.MongoDBHTML)
  end
end
