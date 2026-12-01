defmodule FluffyWeb.SQLDocumentManagementTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.Files
  alias CbcData.Files.{Attachment, StoredFile}
  alias CbcData.Audit
  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.Weed
  alias CbcData.Repo
  alias CbcData.Surveys
  alias CbcData.Surveys.{CoverageEstimate, SiteSurvey}
  alias FluffyWeb.MongoDBController

  setup do
    {:ok, location} = Geography.create_location(%{name: "Edit lake"})
    {:ok, site} = Geography.create_site(%{location_id: location.id, name: "Edit site"})
    {:ok, weed} = ReferenceData.create(Weed, %{common_name: "Water hyacinth"})

    {:ok, survey} =
      Surveys.create_site_survey(%{
        location_id: location.id,
        site_id: site.id,
        surveyed_on: ~D[2026-01-01],
        survey_year: 2026,
        date_precision: "exact",
        survey_type: "Original survey",
        weather: "Clear",
        notes: "Original notes",
        created_by: "owner@example.com",
        approved: true,
        approved_by: "owner@example.com",
        approved_at: DateTime.utc_now() |> DateTime.truncate(:microsecond)
      })

    {:ok, estimate} =
      Surveys.create_coverage_estimate(%{
        site_survey_id: survey.id,
        weed_id: weed.id,
        percentage_cover: Decimal.new("10")
      })

    %{survey: survey, estimate: estimate}
  end

  test "owner can edit a SQL survey and approval is reset", %{survey: survey} do
    conn = session_conn("user", "owner@example.com")
    params = update_params(survey.id)

    conn = MongoDBController.update_document(conn, params)

    assert redirected_to(conn) =~ "/documents/#{survey.id}"

    updated = Repo.get!(SiteSurvey, survey.id)
    assert updated.survey_type == "Updated survey"
    assert updated.weather == "Rain"
    assert updated.notes == "Updated notes"
    assert updated.surveyed_on == ~D[2026-02-03]
    assert updated.survey_year == 2026
    refute updated.approved
    assert is_nil(updated.approved_by)
    assert is_nil(updated.approved_at)
    assert updated.updated_by == "owner@example.com"

    estimate = Repo.get_by!(CoverageEstimate, site_survey_id: survey.id)
    assert Decimal.equal?(estimate.percentage_cover, Decimal.new("42.5"))

    assert Enum.any?(Audit.list_events(), fn event ->
             event.entity_type == "site_survey" and event.action == "update"
           end)
  end

  test "admin can edit another owner's SQL survey", %{survey: survey} do
    conn = session_conn("admin", "admin@example.com")

    conn = MongoDBController.update_document(conn, update_params(survey.id))

    assert redirected_to(conn) =~ "/documents/#{survey.id}"
    assert Repo.get!(SiteSurvey, survey.id).survey_type == "Updated survey"
  end

  test "non-owner cannot edit another owner's SQL survey", %{survey: survey} do
    conn = session_conn("user", "other@example.com")

    conn = MongoDBController.update_document(conn, update_params(survey.id))

    assert conn.status == 403
    assert Repo.get!(SiteSurvey, survey.id).survey_type == "Original survey"
  end

  test "owner can delete a SQL survey and orphaned files are removed", %{survey: survey} do
    {:ok, file} = Files.store("delete photo", "delete.jpg", kind: "photo")

    {:ok, attachment} =
      Files.attach(file, %{site_survey_id: survey.id}, "photo", 0)

    path = Files.LocalDisk.path(file.storage_key)
    conn = session_conn("user", "owner@example.com")

    conn =
      MongoDBController.delete_document(conn, %{
        "id" => Integer.to_string(survey.id),
        "collection" => "Surveys"
      })

    assert redirected_to(conn) == "/records"
    assert Repo.get(SiteSurvey, survey.id) == nil
    assert Repo.get(CbcData.Files.Attachment, attachment.id) == nil
    assert Repo.get(StoredFile, file.id) == nil
    refute File.exists?(path)

    assert Enum.any?(Audit.list_events(), fn event ->
             event.entity_type == "site_survey" and event.action == "delete"
           end)

    assert Enum.any?(Audit.list_events(), fn event ->
             event.entity_type == "stored_file" and event.action == "delete"
           end)
  end

  test "owner can add a photo while editing a SQL survey", %{survey: survey} do
    upload = photo_upload_fixture("edit-photo.jpg")

    conn =
      session_conn("user", "owner@example.com")
      |> MongoDBController.update_document(Map.put(update_params(survey.id), "photos", [upload]))

    assert redirected_to(conn) =~ "/documents/#{survey.id}"

    attachment = Repo.get_by!(Attachment, site_survey_id: survey.id)
    stored_file = Repo.get!(StoredFile, attachment.stored_file_id)
    assert attachment.kind == "photo"
    on_exit(fn -> File.rm(Files.LocalDisk.path(stored_file.storage_key)) end)
  end

  test "owner sees SQL edit controls and edit page", %{survey: survey} do
    conn = session_conn("user", "owner@example.com")

    show_conn = get(conn, ~p"/documents/#{survey.id}?collection=Surveys")
    assert html_response(show_conn, 200) =~ "Edit Document"

    edit_conn = get(conn, ~p"/documents/#{survey.id}?collection=Surveys&edit=true")
    response = html_response(edit_conn, 200)
    assert response =~ "Edit Document"
    refute response =~ "Updated survey"
    refute response =~ "Latitude"
    assert response =~ "Original survey"
  end

  test "non-owner does not see SQL edit controls", %{survey: survey} do
    conn = session_conn("user", "other@example.com")
    conn = get(conn, ~p"/documents/#{survey.id}?collection=Surveys")

    refute html_response(conn, 200) =~ "Edit Document"
  end

  defp update_params(survey_id) do
    %{
      "id" => Integer.to_string(survey_id),
      "collection" => "Surveys",
      "date" => "2026-02-03",
      "year" => "2026",
      "surveyType" => "Updated survey",
      "weather" => "Rain",
      "notes" => "Updated notes",
      "percentCover" => "42.5"
    }
  end

  defp session_conn(role, email) do
    build_conn()
    |> Plug.Test.init_test_session(%{
      role: role,
      profile: %{email: email, given_name: "Form", picture: ""}
    })
    |> Phoenix.Controller.fetch_flash()
  end

  defp photo_upload_fixture(filename) do
    path =
      Path.join(
        System.tmp_dir!(),
        "cbc-edit-upload-#{System.unique_integer([:positive])}-#{filename}"
      )

    File.write!(path, <<0xFF, 0xD8, 0xFF, 0xE0, 0, 16, "JFIF", 0, 1, 0, 0>>)
    on_exit(fn -> File.rm(path) end)

    %Plug.Upload{path: path, filename: filename, content_type: "image/jpeg"}
  end
end
