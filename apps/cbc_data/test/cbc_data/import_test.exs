defmodule CbcData.ImportTest do
  use CbcData.DataCase, async: true

  import Ecto.Query

  alias CbcData.Audit
  alias CbcData.Import
  alias CbcData.Import.{Batch, StagedRecord}
  alias CbcData.ReferenceData.{Agent, Location, Site, Weed}
  alias CbcData.Repo
  alias CbcData.Surveys.{SiteInspection, SiteInspectionWeed, SiteSurvey}

  defp sheets do
    [
      %{name: "Locations", rows: [%{"locationId" => "L1", "location" => "Import lake"}]},
      %{
        name: "Sites",
        rows: [
          %{
            "siteId" => "S1",
            "siteName" => "Import site",
            "locationId" => "L1",
            "latitude" => "-29.5",
            "longitude" => "30.5"
          }
        ]
      },
      %{name: "Weednames", rows: [%{"weedId" => "1", "weedname" => "Azolla"}]},
      %{
        name: "ControlAgents",
        rows: [%{"controlAgentId" => "1", "controlAgent" => "Stenopelmus"}]
      },
      %{
        name: "Surveys",
        rows: [
          %{
            "surveyId" => "SV1",
            "siteId" => "S1",
            "year" => "2026",
            "surveyType" => "General survey"
          }
        ]
      },
      %{
        name: "SurveyWeedAgent",
        rows: [
          %{
            "swaid" => "1",
            "surveyId" => "SV1",
            "weedId" => "1",
            "controlAgentId" => "1"
          }
        ]
      },
      %{
        name: "SiteInspections",
        rows: [
          %{"siteInspectionId" => "1", "siteId" => "S1", "inspectionDate" => "2026-12-01"}
        ]
      },
      %{
        name: "SiteInspectionWeeds",
        rows: [
          %{
            "siteInspectionWeedId" => "1",
            "siteInspectionId" => "1",
            "weedId" => "1",
            "status" => "true"
          }
        ]
      },
      %{name: "WHMeasurements", rows: [%{"whmid" => "1", "surveyId" => "SV1"}]}
    ]
  end

  test "validates without writing and reports skipped sheets" do
    validation = Import.validate_sheets(sheets())

    assert validation.valid?
    assert "WHMeasurements" in validation.skipped_sheets
    assert Enum.find(validation.sheets, &(&1.sheet == "Surveys")).document_count == 1
    assert Repo.aggregate(Batch, :count) == 0
    assert Repo.aggregate(StagedRecord, :count) == 0
  end

  test "stages and imports configured sheets into SQL" do
    assert {:ok, result} = Import.run_sheets(sheets(), "etl@example.com", "test.xlsx")

    assert result.total_processed > 0
    assert result.batch_id
    batch = Repo.get!(Batch, result.batch_id)
    assert batch.status == "completed"
    assert batch.filename == "test.xlsx"

    assert Repo.aggregate(Site, :count) == 1
    assert Repo.get_by!(Site, legacy_site_id: "S1").name == "Import site"
    assert Repo.get_by!(Location, legacy_location_id: "L1").name == "Import lake"
    assert Repo.get_by!(Weed, legacy_weed_id: 1).common_name == "Azolla"
    assert Repo.get_by!(Agent, legacy_control_agent_id: 1).common_name == "Stenopelmus"
    assert Repo.get_by!(SiteSurvey, legacy_survey_id: "SV1").survey_year == 2026
    assert Repo.get_by!(SiteInspection, legacy_inspection_id: "1").site_id
    assert Repo.get_by!(SiteInspectionWeed, legacy_inspection_weed_id: 1).status == "present"

    staged_count = Repo.aggregate(StagedRecord, :count)
    assert staged_count > 0

    assert Repo.aggregate(from(r in StagedRecord, where: r.status == "imported"), :count) ==
             staged_count

    assert Enum.any?(Audit.list_events(), fn event ->
             event.source == "etl" and
               event.metadata["batch_id"] == result.batch_id
           end)
  end

  test "quarantines duplicate site identities without guessing" do
    duplicate_sheets =
      sheets()
      |> Enum.map(fn
        %{name: "Sites"} = sheet ->
          %{
            sheet
            | rows: [
                %{
                  "siteId" => "S1",
                  "siteName" => "Duplicate site A",
                  "locationId" => "L1"
                },
                %{
                  "siteId" => "S1",
                  "siteName" => "Duplicate site B",
                  "locationId" => "L1"
                }
              ]
          }

        sheet ->
          sheet
      end)

    validation = Import.validate_sheets(duplicate_sheets)
    assert validation.valid?
    assert Enum.find(validation.sheets, &(&1.sheet == "Sites")).duplicate_identity_count == 1

    assert {:ok, result} = Import.run_sheets(duplicate_sheets, "etl@example.com", "dupes.xlsx")
    batch = Repo.get!(Batch, result.batch_id)
    assert batch.status == "completed"

    assert Repo.aggregate(Site, :count) == 0

    assert Repo.aggregate(
             from(r in StagedRecord,
               where: r.import_batch_id == ^batch.id and r.status == "quarantined"
             ),
             :count
           ) > 0
  end

  test "rejects invalid workbook rows before creating a batch" do
    invalid =
      sheets()
      |> Enum.map(fn
        %{name: "Sites"} = sheet ->
          %{sheet | rows: [%{"siteName" => "Missing site id"}]}

        sheet ->
          sheet
      end)

    validation = Import.validate_sheets(invalid)
    refute validation.valid?

    assert {:error, {:validation_failed, _validation}} =
             Import.run_sheets(invalid, "etl@example.com", "bad.xlsx")

    assert Repo.aggregate(Batch, :count) == 0
    assert Repo.aggregate(StagedRecord, :count) == 0
  end

  test "reruns create new batches without duplicate records" do
    assert {:ok, first} = Import.run_sheets(sheets(), "etl@example.com", "first.xlsx")
    assert {:ok, second} = Import.run_sheets(sheets(), "etl@example.com", "second.xlsx")

    assert first.batch_id != second.batch_id
    assert Repo.aggregate(SiteSurvey, :count) == 1
    assert Repo.aggregate(SiteInspection, :count) == 1

    expected_staged =
      Enum.count(sheets(), fn sheet -> sheet.name != "WHMeasurements" end) * 2

    assert Repo.aggregate(StagedRecord, :count) == expected_staged
  end
end
