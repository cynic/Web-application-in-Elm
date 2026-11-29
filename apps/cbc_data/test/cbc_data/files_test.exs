defmodule CbcData.FilesTest do
  use CbcData.DataCase, async: true

  alias CbcData.Files
  alias CbcData.Geography
  alias CbcData.ReferenceData
  alias CbcData.ReferenceData.Surveyor
  alias CbcData.Surveys

  test "stores bytes on disk and deduplicates by hash" do
    contents = "a stored publication\n"

    assert {:ok, file} =
             Files.store(contents, "publication.pdf",
               kind: "publication",
               content_type: "application/pdf",
               audit: %{source: "etl"}
             )

    assert file.byte_size == byte_size(contents)
    assert String.length(file.sha256) == 64
    assert Files.read(file) == {:ok, contents}
    assert File.exists?(Files.LocalDisk.path(file.storage_key))

    assert {:ok, same_file} =
             Files.store(contents, "publication-again.pdf",
               kind: "publication",
               content_type: "application/pdf"
             )

    assert same_file.id == file.id

    on_exit(fn -> File.rm(Files.LocalDisk.path(file.storage_key)) end)
  end

  test "attaches a stored file to exactly one owner" do
    {:ok, location} = Geography.create_location(%{name: "Attachments"})
    {:ok, site} = Geography.create_site(%{location_id: location.id, name: "Attachments site"})
    {:ok, surveyor} = ReferenceData.create(Surveyor, %{name: "Test Surveyor"})

    {:ok, survey} =
      Surveys.create_site_survey(%{
        location_id: location.id,
        site_id: site.id,
        surveyor_id: surveyor.id,
        surveyed_on: ~D[2026-01-01]
      })

    {:ok, file} = Files.store("photo bytes", "photo.jpg", kind: "photo")
    assert {:ok, attachment} = Files.attach(file, %{site_survey_id: survey.id}, "photo")
    assert attachment.site_survey_id == survey.id
    assert attachment.kind == "photo"

    assert {:error, changeset} = Files.attach(file, %{}, "photo")
    assert changeset.errors[:site_survey_id]

    on_exit(fn -> File.rm(Files.LocalDisk.path(file.storage_key)) end)
  end
end
