defmodule CbcData.Import do
  @moduledoc """
  SQL workbook migration: validate, stage every configured row, then import.

  Validation is read-only. Import creates an `import_batches` record,
  stages source rows, and delegates idempotent writes to `CbcData.CSV`.
  """

  import Ecto.Query

  alias CbcData.CSV
  alias CbcData.Import.{Batch, StagedRecord, Workbook}
  alias CbcData.Repo

  @sheet_config [
    {"Locations", "Locations", ["locationId"]},
    {"Sites", "Sites", ["siteId"]},
    {"Weednames", "WeedNames", ["weedId"]},
    {"ControlAgents", "ControlAgents", ["controlAgentId"]},
    {"Implementers", "Implementers", ["implementerId"]},
    {"Surveys", "Surveys", ["surveyId"]},
    {"SurveyWeedAgent", "SurveyWeedAgent", ["swaid"]},
    {"SurveyControlAgents", "SurveyControlAgents", ["id"]},
    {"SiteInspections", "SiteInspections", ["siteInspectionId"]},
    {"SiteInspectionWeeds", "SiteInspectionWeeds", ["siteInspectionWeedId"]}
  ]

  def sheet_config, do: @sheet_config

  def validate(path) do
    with {:ok, sheets} <- Workbook.read(path) do
      {:ok, validate_sheets(sheets)}
    end
  end

  def validate_sheets(sheets) do
    by_name = Map.new(sheets, fn sheet -> {sheet.name, sheet.rows} end)
    configured_names = Enum.map(@sheet_config, fn {sheet, _, _} -> sheet end) |> MapSet.new()

    results =
      Enum.map(@sheet_config, fn {sheet_name, collection, identity_fields} ->
        rows = Map.get(by_name, sheet_name, [])

        missing =
          Enum.count(rows, fn row ->
            Enum.any?(identity_fields, fn field -> blank?(Map.get(row, field)) end)
          end)

        duplicates =
          rows
          |> Enum.group_by(&Map.take(&1, identity_fields))
          |> Enum.count(fn {_identity, matching} -> length(matching) > 1 end)

        %{
          sheet: sheet_name,
          collection: collection,
          document_count: length(rows),
          missing_identity_count: missing,
          duplicate_identity_count: duplicates,
          valid?: missing == 0
        }
      end)

    skipped =
      sheets
      |> Enum.reject(fn sheet -> MapSet.member?(configured_names, sheet.name) end)
      |> Enum.map(& &1.name)
      |> Enum.sort()

    %{
      valid?: Enum.all?(results, & &1.valid?),
      sheets: results,
      skipped_sheets: skipped
    }
  end

  def run(path, actor_email) do
    filename = Path.basename(path)

    with {:ok, sheets} <- Workbook.read(path) do
      run_sheets(sheets, actor_email, filename)
    end
  end

  def run_sheets(sheets, actor_email, filename \\ "workbook") do
    validation = validate_sheets(sheets)

    if validation.valid? do
      with {:ok, batch} <- create_batch(filename, actor_email),
           :ok <- stage_sheets(batch, sheets),
           partition = partition_sheets(sheets),
           :ok <- quarantine_invalid(batch, partition),
           {:ok, results} <- import_sheets(batch, partition, actor_email) do
        total_processed = Enum.sum(Enum.map(results, & &1.processed_count))
        now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

        {:ok, batch} =
          update_batch(batch, %{
            status: "completed",
            counts: %{total_processed: total_processed},
            finished_at: now
          })

        {:ok,
         %{
           batch_id: batch.id,
           validation: validation,
           imported: results,
           total_processed: total_processed
         }}
      end
    else
      {:error, {:validation_failed, validation}}
    end
  end

  defp create_batch(filename, actor_email) do
    %Batch{}
    |> Batch.changeset(%{
      filename: filename,
      actor_email: actor_email,
      status: "running",
      started_at: DateTime.utc_now() |> DateTime.truncate(:microsecond)
    })
    |> Repo.insert()
  end

  defp stage_sheets(batch, sheets) do
    by_name = Map.new(sheets, fn sheet -> {sheet.name, sheet.rows} end)

    try do
      Enum.each(@sheet_config, fn {sheet_name, collection, _identity_fields} ->
        by_name
        |> Map.get(sheet_name, [])
        |> Enum.with_index(2)
        |> Enum.each(fn {row, row_number} ->
          %StagedRecord{}
          |> StagedRecord.changeset(%{
            import_batch_id: batch.id,
            sheet: sheet_name,
            collection: collection,
            row_number: row_number,
            status: "pending",
            raw: row
          })
          |> Repo.insert!()
        end)
      end)

      :ok
    rescue
      exception ->
        mark_batch_failed(batch, %{stage: Exception.message(exception)})
        {:error, {:staging_failed, exception}}
    end
  end

  defp import_sheets(batch, partition, actor_email) do
    audit = %{source: "etl", actor_email: actor_email, metadata: %{batch_id: batch.id}}

    Enum.reduce_while(@sheet_config, {:ok, []}, fn {sheet_name, collection, _fields},
                                                   {:ok, acc} ->
      rows = partition.valid |> Map.get(sheet_name, []) |> Enum.map(&elem(&1, 1))

      if rows == [] do
        mark_pending(batch, sheet_name, "imported")
        {:cont, {:ok, acc}}
      else
        case CSV.import(collection, rows, audit) do
          {:ok, counts} ->
            processed = counts.inserted + counts.updated + counts.unchanged
            mark_pending(batch, sheet_name, "imported")

            {:cont,
             {:ok,
              acc ++
                [
                  %{
                    sheet: sheet_name,
                    collection: collection,
                    processed_count: processed,
                    counts: counts
                  }
                ]}}

          {:error, reason} ->
            mark_pending(batch, sheet_name, "failed", inspect(reason))
            mark_batch_failed(batch, %{sheet: sheet_name, reason: inspect(reason)})
            {:halt, {:error, {:import_failed, sheet_name, reason}}}
        end
      end
    end)
  end

  defp quarantine_invalid(batch, partition) do
    Enum.each(partition.invalid, fn {sheet_name, rows} ->
      rows
      |> Enum.group_by(fn {_row_number, _row, reason} -> reason end)
      |> Enum.each(fn {reason, group} ->
        row_numbers = Enum.map(group, fn {row_number, _row, _reason} -> row_number end)
        now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

        Repo.update_all(
          from(record in StagedRecord,
            where:
              record.import_batch_id == ^batch.id and record.sheet == ^sheet_name and
                record.row_number in ^row_numbers
          ),
          set: [status: "quarantined", error: inspect(reason), updated_at: now]
        )
      end)
    end)

    :ok
  end

  defp partition_sheets(sheets) do
    indexed =
      Map.new(sheets, fn sheet ->
        rows =
          sheet.rows
          |> Enum.with_index(2)
          |> Enum.map(fn {row, row_number} -> {row_number, row} end)

        {sheet.name, rows}
      end)

    valid_sites = valid_sites(indexed)
    valid_weeds = valid_weeds(indexed)
    valid_agents = valid_agents(indexed)
    valid_surveys = valid_surveys(indexed, valid_sites)
    valid_inspections = valid_inspections(indexed, valid_sites)

    Enum.reduce(@sheet_config, %{valid: %{}, invalid: %{}}, fn {sheet_name, collection, fields},
                                                               acc ->
      rows = Map.get(indexed, sheet_name, [])
      duplicates = duplicate_identity_keys(rows, fields)

      {valid, invalid} =
        Enum.reduce(rows, {[], []}, fn {row_number, row}, {valid, invalid} ->
          case invalid_reason(
                 collection,
                 row,
                 fields,
                 duplicates,
                 valid_sites,
                 valid_weeds,
                 valid_agents,
                 valid_surveys,
                 valid_inspections
               ) do
            nil -> {valid ++ [{row_number, row}], invalid}
            reason -> {valid, invalid ++ [{row_number, row, reason}]}
          end
        end)

      %{
        valid: Map.put(acc.valid, sheet_name, valid),
        invalid: Map.put(acc.invalid, sheet_name, invalid)
      }
    end)
  end

  defp invalid_reason(
         collection,
         row,
         fields,
         duplicates,
         valid_sites,
         valid_weeds,
         valid_agents,
         valid_surveys,
         valid_inspections
       ) do
    cond do
      Enum.any?(fields, fn field -> blank?(row_value(row, field)) end) ->
        :missing_identity

      MapSet.member?(duplicates, Map.take(row, fields)) ->
        :duplicate_identity

      collection in ["Surveys", "SiteInspections"] and
          not MapSet.member?(valid_sites, row_value(row, "siteId")) ->
        :unknown_site

      collection == "Surveys" and
          not MapSet.member?(valid_surveys, row_value(row, "surveyId")) ->
        :survey_quarantine

      collection == "SurveyWeedAgent" and
          not MapSet.member?(valid_surveys, row_value(row, "surveyId")) ->
        :unknown_survey

      collection == "SurveyWeedAgent" and
          not MapSet.member?(valid_weeds, row_value(row, "weedId")) ->
        :unknown_weed

      collection == "SurveyWeedAgent" and
        present?(row_value(row, "controlAgentId")) and
          not MapSet.member?(valid_agents, row_value(row, "controlAgentId")) ->
        :unknown_agent

      collection == "SurveyControlAgents" and
          not MapSet.member?(valid_surveys, row_value(row, "surveyId")) ->
        :unknown_survey

      collection == "SurveyControlAgents" and
          not MapSet.member?(valid_agents, row_value(row, "controlAgentId")) ->
        :unknown_agent

      collection == "SiteInspectionWeeds" and
          not MapSet.member?(valid_inspections, row_value(row, "siteInspectionId")) ->
        :unknown_site_inspection

      collection == "SiteInspectionWeeds" and
          not MapSet.member?(valid_weeds, row_value(row, "weedId")) ->
        :unknown_weed

      true ->
        nil
    end
  end

  defp valid_sites(indexed) do
    rows = Map.get(indexed, "Sites", [])
    duplicates = duplicate_identity_keys(rows, ["siteId"])

    rows
    |> Enum.reject(fn {_row, row} ->
      blank?(row_value(row, "siteId")) or
        blank?(row_value(row, "siteName")) or
        MapSet.member?(duplicates, Map.take(row, ["siteId"]))
    end)
    |> Enum.map(fn {_row, row} -> to_string(row_value(row, "siteId")) end)
    |> MapSet.new()
  end

  defp valid_weeds(indexed) do
    indexed
    |> Map.get("Weednames", [])
    |> Enum.reject(fn {_row, row} ->
      blank?(row_value(row, "weedId")) or blank?(row_value(row, "weedname"))
    end)
    |> Enum.map(fn {_row, row} -> to_string(row_value(row, "weedId")) end)
    |> MapSet.new()
  end

  defp valid_agents(indexed) do
    indexed
    |> Map.get("ControlAgents", [])
    |> Enum.reject(fn {_row, row} ->
      blank?(row_value(row, "controlAgentId")) or
        blank?(row_value(row, "controlAgent"))
    end)
    |> Enum.map(fn {_row, row} -> to_string(row_value(row, "controlAgentId")) end)
    |> MapSet.new()
  end

  defp valid_surveys(indexed, valid_sites) do
    indexed
    |> Map.get("Surveys", [])
    |> Enum.reject(fn {_row, row} ->
      blank?(row_value(row, "surveyId")) or
        not MapSet.member?(valid_sites, row_value(row, "siteId")) or
        (blank?(row_value(row, "date")) and blank?(row_value(row, "year")))
    end)
    |> Enum.map(fn {_row, row} -> to_string(row_value(row, "surveyId")) end)
    |> MapSet.new()
  end

  defp valid_inspections(indexed, valid_sites) do
    indexed
    |> Map.get("SiteInspections", [])
    |> Enum.reject(fn {_row, row} ->
      blank?(row_value(row, "siteInspectionId")) or
        not MapSet.member?(valid_sites, row_value(row, "siteId"))
    end)
    |> Enum.map(fn {_row, row} -> to_string(row_value(row, "siteInspectionId")) end)
    |> MapSet.new()
  end

  defp duplicate_identity_keys(rows, fields) do
    rows
    |> Enum.map(fn {_row_number, row} -> Map.take(row, fields) end)
    |> Enum.frequencies()
    |> Enum.filter(fn {_identity, count} -> count > 1 end)
    |> Enum.map(fn {identity, _count} -> identity end)
    |> MapSet.new()
  end

  defp mark_pending(batch, sheet_name, status, error \\ nil) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    Repo.update_all(
      from(record in StagedRecord,
        where:
          record.import_batch_id == ^batch.id and record.sheet == ^sheet_name and
            record.status == "pending"
      ),
      set: [status: status, error: error, updated_at: now]
    )
  end

  defp mark_batch_failed(batch, errors) do
    update_batch(batch, %{
      status: "failed",
      errors: errors,
      finished_at: DateTime.utc_now() |> DateTime.truncate(:microsecond)
    })
  end

  defp update_batch(batch, attrs) do
    batch
    |> Batch.changeset(attrs)
    |> Repo.update()
  end

  defp blank?(nil), do: true
  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(_value), do: false

  defp present?(value), do: not blank?(value)

  defp row_value(row, key) when is_map(row), do: Map.get(row, key)
  defp row_value(_row, _key), do: nil
end
