defmodule WaterWeeds.DataNormalizerTest do
  use ExUnit.Case, async: true

  alias WaterWeeds.DataNormalizer

  test "normalizes legacy headers to camelCase" do
    assert DataNormalizer.to_camel_case("COUNTRY_ID") == "countryId"
    assert DataNormalizer.to_camel_case("% Cover") == "percentCover"
    assert DataNormalizer.to_camel_case("Survey_Image_ID") == "surveyImageId"
  end

  test "normalizes all map keys without changing values" do
    assert DataNormalizer.normalize_keys(%{"SITE_ID" => "S1", "Year" => 2024}) == %{
             "siteId" => "S1",
             "year" => 2024
           }
  end

  test "normalizes separate latitude and longitude into a GeoJSON point" do
    assert {:ok, normalized} =
             DataNormalizer.normalize_location(%{
               "latitude" => "-33.3",
               "longitude" => "26.5"
             })

    assert normalized["geospatialCoordinates"] == %{
             "type" => "Point",
             "coordinates" => [26.5, -33.3]
           }
  end

  test "rejects out-of-range coordinates" do
    assert {:error, _reason} =
             DataNormalizer.normalize_location(%{
               "latitude" => "91",
               "longitude" => "26.5"
             })
  end
end
