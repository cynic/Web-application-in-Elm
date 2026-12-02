defmodule FluffyWeb.HistoricalPhotoImporterTest do
  use FluffyWeb.ConnCase, async: true

  alias CbcData.Files
  alias CbcData.Files.{Attachment, StoredFile}
  alias CbcData.Repo
  alias CbcData.Surveys
  alias FluffyWeb.HistoricalPhotoImporter

  @drive_url "https://drive.google.com/file/d/abcdefghijklmnop/view"

  setup do
    {:ok, survey} =
      Surveys.create_site_survey(%{
        legacy_survey_id: "SV1",
        date_precision: "unknown"
      })

    %{survey: survey}
  end

  test "imports a Drive photo to disk and attaches it", %{survey: survey} do
    assert {:ok, counts} =
             run_import([source(1)], fn _url, opts ->
               http_response(opts)
             end)

    assert counts.imported == 1
    assert counts.reused == 0
    assert counts.failed == 0
    assert counts.linked_records == 1

    file = Files.get_by_drive_file_id("abcdefghijklmnop")
    assert file.kind == "photo"
    assert file.drive_file_id == "abcdefghijklmnop"
    assert file.source_path == "C:\\surveys\\photo.jpg"

    attachment = Repo.get_by!(Attachment, site_survey_id: survey.id, stored_file_id: file.id)
    assert attachment.legacy_image_number == 17

    on_exit(fn -> File.rm(Files.LocalDisk.path(file.storage_key)) end)
  end

  test "reuses an existing import by Drive file ID", %{survey: survey} do
    stub = fn _url, opts -> http_response(opts) end

    assert {:ok, first} = run_import([source(1)], stub)
    assert first.imported == 1

    assert {:ok, second} = run_import([source(1)], stub)
    assert second.imported == 0
    assert second.reused == 1

    file = Files.get_by_drive_file_id("abcdefghijklmnop")
    assert Repo.aggregate(Attachment, :count) == 1
    assert Repo.get_by!(Attachment, site_survey_id: survey.id).stored_file_id == file.id

    on_exit(fn -> File.rm(Files.LocalDisk.path(file.storage_key)) end)
  end

  test "reports unresolved records and unknown surveys" do
    assert {:ok, counts} =
             run_import(
               [
                 %{"surveyImageId" => 1, "surveyId" => "SV1", "hlImage" => "old.jpg"},
                 source(2) |> Map.put("surveyId", "missing")
               ],
               fn _url, opts -> http_response(opts) end
             )

    assert counts.unresolved == 1
    assert counts.failed == 1
    assert [%{reason: :unknown_survey}] = counts.errors
  end

  test "reports duplicate source records without importing them" do
    records = [source(1), source(1)]

    assert {:ok, counts} =
             run_import(records, fn _url, opts -> http_response(opts) end)

    assert counts.failed == 2
    assert counts.imported == 0
    assert Repo.aggregate(StoredFile, :count) == 0
    assert Repo.aggregate(Attachment, :count) == 0
  end

  defp run_import(records, http_get) do
    HistoricalPhotoImporter.run_sql_records(records, "token",
      http_get: http_get,
      audit: %{source: "etl", actor_email: "etl@example.com"}
    )
  end

  defp source(number) do
    %{
      "surveyImageId" => number,
      "surveyId" => "SV1",
      "hlImageNumber" => 17,
      "hlImage" => "C:\\surveys\\photo.jpg",
      "driveUrl" => @drive_url
    }
  end

  defp http_response(opts) do
    params = Keyword.get(opts, :params, [])

    cond do
      Keyword.has_key?(params, :fields) ->
        {:ok,
         %{
           status: 200,
           body: %{
             "name" => "photo.jpg",
             "mimeType" => "image/jpeg",
             "capabilities" => %{"canDownload" => true}
           }
         }}

      Keyword.get(params, :alt) == "media" ->
        {:ok, %{status: 200, body: "photo bytes"}}

      true ->
        {:ok, %{status: 404, body: %{}}}
    end
  end
end
