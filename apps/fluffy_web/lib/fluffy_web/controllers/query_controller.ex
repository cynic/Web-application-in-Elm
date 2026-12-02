defmodule FluffyWeb.QueryController do
  use FluffyWeb, :controller

  def survey_details(conn, %{"survey_id" => reference}) do
    case CbcData.Compat.survey_details(reference) do
      {:ok, details} ->
        json(conn, details)

      :error ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Survey not found"})
    end
  end
end
