defmodule FluffyWeb.SQLUploadTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.Surveys
  alias FluffyWeb.PageController

  test "creates a survey through the SQL upload path", %{conn: conn} do
    upload_path =
      Path.join(System.tmp_dir!(), "cbc-sql-upload-#{System.unique_integer([:positive])}.jpg")

    File.write!(upload_path, "photo bytes")

    on_exit(fn -> File.rm(upload_path) end)

    conn =
      conn
      |> Plug.Test.init_test_session(%{
        role: "user",
        profile: %{email: "uploader@example.com"}
      })

    params = %{
      "surveyType" => "Post-release evaluation",
      "weed" => "Water hyacinth",
      "controlAgent" => "Neochetina bruchi",
      "geospatialCoordinates" => %{
        "type" => "Point",
        "coordinates" => [30.5, -29.5]
      },
      "province" => "KwaZulu-Natal",
      "country" => "South Africa",
      "site" => "HTTP upload site",
      "date" => "11/30/2026",
      "notes" => "Uploaded through the controller",
      "weeds" => Jason.encode!([%{"name" => "Azolla", "present" => true}]),
      "otherWeeds" => "[]",
      "_csrf_token" => "test",
      "photos" => [
        %Plug.Upload{
          path: upload_path,
          filename: "photo.jpg",
          content_type: "image/jpeg"
        }
      ]
    }

    conn = PageController.upload(conn, params)
    response = json_response(conn, 200)

    assert response["status"] == "success"
    assert is_binary(response["id"])

    survey = Surveys.get_site_survey!(String.to_integer(response["id"]))
    assert survey.site.name == "HTTP upload site"
    assert survey.survey_type == "Post-release evaluation"
    assert length(survey.attachments) == 1
    assert hd(survey.attachments).kind == "photo"
    assert survey.created_by == "uploader@example.com"
  end
end
