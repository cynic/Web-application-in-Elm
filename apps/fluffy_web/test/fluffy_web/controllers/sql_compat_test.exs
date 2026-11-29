defmodule FluffyWeb.SQLCompatTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.{Surveyor, Weed}
  alias CbcData.Surveys

  setup do
    {:ok, location} = Geography.create_location(%{name: "SQL compatibility lake"})

    {:ok, site} =
      Geography.create_site(%{
        location_id: location.id,
        name: "SQL compatibility site",
        resolution_status: "verified"
      })

    {:ok, surveyor} = ReferenceData.create(Surveyor, %{name: "SQL Surveyor"})
    {:ok, weed} = ReferenceData.create(Weed, %{common_name: "Water hyacinth"})

    {:ok, survey} =
      Surveys.create_site_survey(%{
        location_id: location.id,
        site_id: site.id,
        surveyor_id: surveyor.id,
        surveyed_on: ~D[2026-04-01],
        survey_year: 2026,
        legacy_survey_id: "sql-compat-1"
      })

    {:ok, _weed_survey} =
      Surveys.create_weed_survey(%{
        site_survey_id: survey.id,
        weed_id: weed.id,
        kind: "water_hyacinth"
      })

    %{survey: survey}
  end

  test "lists surveys from the SQL compatibility layer", %{conn: conn, survey: survey} do
    conn = get(conn, "/api/Mongodb/document?collection=Surveys")

    response = json_response(conn, 200)
    assert response["isAdmin"] == false
    assert [document] = response["documents"]
    assert document["id"] == to_string(survey.id)
    assert document["surveyId"] == "sql-compat-1"
    assert document["site"] == "SQL compatibility site"
  end

  test "searches surveys from the SQL compatibility layer", %{conn: conn} do
    conn =
      get(
        conn,
        "/api/Mongodb/document/search?collection=Surveys&search=compatibility"
      )

    assert [document] = json_response(conn, 200)["documents"]
    assert document["surveyId"] == "sql-compat-1"
  end

  test "returns survey details from the SQL compatibility layer", %{conn: conn, survey: survey} do
    conn = get(conn, "/api/query/surveys/#{survey.id}")

    details = json_response(conn, 200)
    assert details["survey"]["surveyId"] == "sql-compat-1"
    assert details["site"]["siteName"] == "SQL compatibility site"
    assert details["siteStatus"] == "available"
  end

  test "renders a read-only SQL document page", %{conn: conn, survey: survey} do
    conn = get(conn, "/documents/#{survey.id}?collection=Surveys")

    assert html_response(conn, 200) =~ "Document Details"
    refute html_response(conn, 200) =~ "Edit Document"
  end
end
