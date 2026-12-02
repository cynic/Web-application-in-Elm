defmodule FluffyWeb.NavigationTest do
  use FluffyWeb.ConnCase, async: true

  @profile %{email: "reader@example.com", given_name: "Reader", picture: ""}

  test "public pages expose the main data, contribution, record, and help routes", %{conn: conn} do
    body = conn |> get(~p"/") |> html_response(200)

    assert body =~ ~s(href="/surveys")
    assert body =~ ~s(href="/combined")
    assert body =~ ~s(href="/uploadpage")
    assert body =~ ~s(href="/records/sites")
    assert body =~ ~s(href="/records/locations")
    assert body =~ ~s(href="/records/countries")
    assert body =~ ~s(href="/records/continents")
    assert body =~ ~s(href="/publish")
    assert body =~ ~s(href="/help")
    assert body =~ ~s(href="/help/csv")
    assert body =~ ~s(href="/contact")
  end

  test "CSV format guide documents supported formats", %{conn: conn} do
    body = conn |> get(~p"/help/csv") |> html_response(200)

    assert body =~ "CSV format guide"
    assert body =~ "all-or-nothing"
    assert body =~ "SurveyWeedAgent"
    assert body =~ "surveyId"
    assert body =~ "siteInspectionWeedId"
    assert body =~ "/csvupload?collection=Surveys"

    for collection <- CbcData.CSV.supported() do
      assert body =~ collection
    end
  end

  test "admin tools are shown only to administrators", %{conn: conn} do
    public_body = conn |> get(~p"/") |> html_response(200)
    refute public_body =~ ~s(href="/admin/migration")

    admin_conn =
      build_conn()
      |> Plug.Test.init_test_session(%{role: "admin", profile: @profile})

    admin_body = admin_conn |> get(~p"/") |> html_response(200)
    assert admin_body =~ ~s(href="/admin/migration")
    assert admin_body =~ ~s(href="/records/implementers")
    assert admin_body =~ "ADMIN"
  end

  test "site and location collection pages load their Elm entrypoints", %{conn: conn} do
    sites_body = conn |> get(~p"/records/sites") |> html_response(200)
    assert sites_body =~ "sites.js"
    assert sites_body =~ ~s(href="/records/sites")

    locations_body = conn |> get(~p"/records/locations") |> html_response(200)
    assert locations_body =~ "locations.js"
    assert locations_body =~ ~s(href="/records/locations")
  end
end
