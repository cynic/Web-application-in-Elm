defmodule CbcData.Compat do
  @moduledoc """
  Legacy-shaped JSON projections for the existing Elm applications.

  The canonical schema remains normalized; this module is the boundary that
  preserves the camelCase API shape during the Mongo-to-SQL transition.
  """

  alias CbcData.Geography.LocationHierarchyAssignment
  alias CbcData.ReferenceData.Location
  alias CbcData.ReferenceData.Site
  alias CbcData.Surveys.SiteSurvey

  def site_survey_summary(%SiteSurvey{} = survey) do
    %{
      "id" => to_string(survey.id),
      "surveyId" => survey.legacy_survey_id,
      "date" => format_date(survey.surveyed_on),
      "year" => survey.survey_year && to_string(survey.survey_year),
      "datePrecision" => survey.date_precision,
      "siteId" => survey.site && (survey.site.legacy_site_id || to_string(survey.site_id)),
      "site" => survey.site && survey.site.name,
      "sitename" => survey.site && survey.site.name,
      "location" => survey.location && survey.location.name,
      "notes" => survey.notes,
      "weather" => survey.weather,
      "approved" => survey.approved,
      "approvedBy" => survey.approved_by,
      "approvedAt" => format_datetime(survey.approved_at)
    }
  end

  def location(%Location{} = location) do
    %{
      "id" => to_string(location.id),
      "locationId" => location.legacy_location_id,
      "location" => location.name,
      "name" => location.name,
      "nickname" => location.nickname,
      "coordinates" => format_point(location.coordinates)
    }
  end

  def site(%Site{} = site) do
    %{
      "id" => to_string(site.id),
      "siteId" => site.legacy_site_id,
      "siteName" => site.name,
      "sitename" => site.name,
      "locationId" => site.location_id && to_string(site.location_id),
      "resolutionStatus" => site.resolution_status
    }
  end

  def hierarchy(assignments) when is_list(assignments) do
    Map.new(assignments, fn %LocationHierarchyAssignment{} = assignment ->
      version = assignment.administrative_unit_version
      unit = version && version.unit

      {assignment.level,
       %{
         "level" => assignment.level,
         "name" => version && version.name,
         "code" => unit && unit.code,
         "validFrom" => format_date(assignment.valid_from),
         "validTo" => format_date(assignment.valid_to),
         "method" => assignment.method,
         "source" => assignment.source
       }}
    end)
  end

  defp format_date(nil), do: nil
  defp format_date(%Date{} = date), do: Date.to_iso8601(date)

  defp format_datetime(nil), do: nil

  defp format_datetime(%DateTime{} = datetime),
    do: datetime |> DateTime.truncate(:second) |> DateTime.to_iso8601()

  defp format_point(nil), do: nil
  defp format_point(%Geo.Point{coordinates: {lon, lat}}), do: "#{lat}, #{lon}"
  defp format_point(other), do: other
end
