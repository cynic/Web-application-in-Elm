defmodule CbcData.Import.Workbook do
  @moduledoc """
  Reads CBC Excel workbooks into normalized row maps.

  This is intentionally read-only. Validation and import are separate steps.
  """

  @doc """
  Returns all non-empty rows for every worksheet.

  Each sheet is `%{name: name, rows: [map]}` where row maps use the same
  camelCase field names as the CSV upload path.
  """
  def read(file_path) do
    with {:ok, xlsx} <- open(file_path) do
      try do
        sheets =
          xlsx
          |> sheet_names()
          |> Enum.with_index()
          |> Enum.map(fn {name, index} -> read_sheet(file_path, name, index) end)

        {:ok, sheets}
      after
        close(xlsx)
      end
    end
  end

  defp open(file_path) do
    case Xlsxir.XlsxFile.initialize(file_path) do
      %Xlsxir.XlsxFile{} = xlsx -> {:ok, xlsx}
      {:error, reason} -> {:error, {:invalid_workbook, reason}}
    end
  end

  defp sheet_names(xlsx) do
    Regex.scan(~r/<sheet\b[^>]*\bname="([^"]+)"/, xlsx.workbook_xml_file.content)
    |> Enum.map(fn [_, name] -> decode_xml(name) end)
  end

  defp read_sheet(file_path, name, index) do
    case Xlsxir.multi_extract(file_path, index) do
      {:ok, table_id} ->
        try do
          rows =
            table_id
            |> Xlsxir.get_list()
            |> rows_to_maps()

          %{name: name, rows: rows}
        after
          Xlsxir.close(table_id)
        end

      _ ->
        %{name: name, rows: []}
    end
  end

  defp rows_to_maps([]), do: []

  defp rows_to_maps([headers | data_rows]) do
    columns =
      headers
      |> Enum.with_index()
      |> Enum.reject(fn {header, _index} -> blank?(header) end)
      |> Enum.map(fn {header, index} ->
        {index, camelize(to_string(header))}
      end)

    data_rows
    |> Enum.reject(&Enum.all?(&1, fn value -> blank?(value) end))
    |> Enum.map(fn row ->
      columns
      |> Map.new(fn {index, key} -> {key, Enum.at(row, index)} end)
      |> normalize_ids()
    end)
  end

  defp normalize_ids(row) do
    Map.new(row, fn {key, value} -> {key, normalize_id(key, value)} end)
  end

  defp normalize_id(key, value)
       when key in ~w(siteId locationId surveyId surveyImageId swaid siteInspectionId siteInspectionWeedId weedId controlAgentId whmid plantNumber barId implementerId id) do
    case value do
      value when is_integer(value) -> Integer.to_string(value)
      value when is_float(value) and value == trunc(value) -> Integer.to_string(trunc(value))
      value when is_float(value) -> Float.to_string(value)
      value when is_binary(value) -> String.trim(value)
      _ -> value
    end
  end

  defp normalize_id(_key, value), do: value

  defp camelize(value) do
    value
    |> String.trim()
    |> String.replace("%", " Percent ")
    |> String.replace(~r/([A-Z]+)([A-Z][a-z])/, "\\1 \\2")
    |> String.replace(~r/([a-z0-9])([A-Z])/, "\\1 \\2")
    |> String.replace(~r/[^a-zA-Z0-9]+/, " ")
    |> String.split(" ", trim: true)
    |> case do
      [] ->
        ""

      [first | rest] ->
        String.downcase(first) <>
          Enum.map_join(rest, fn word -> word |> String.downcase() |> String.capitalize() end)
    end
  end

  defp blank?(nil), do: true
  defp blank?(value) when is_binary(value), do: String.trim(value) == ""
  defp blank?(_value), do: false

  defp decode_xml(value) do
    value
    |> String.replace("&amp;", "&")
    |> String.replace("&quot;", "\"")
    |> String.replace("&apos;", "'")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
  end

  defp close(xlsx) do
    [xlsx.shared_strings, xlsx.styles, xlsx.workbook]
    |> Enum.reject(&is_nil/1)
    |> Enum.each(fn table ->
      if :ets.info(table) != :undefined do
        :ets.delete(table)
      end
    end)

    :ok
  end
end
