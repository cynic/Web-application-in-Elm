defmodule CbcData.GeographyTest do
  use CbcData.DataCase, async: true

  alias CbcData.Geography
  alias CbcData.ReferenceData.Location

  test "resolves the historical and current hierarchy by date" do
    {:ok, location} = Geography.create_location(%{name: "Midmar Dam"})

    {:ok, municipality} =
      Geography.create_administrative_unit(%{
        level: "municipality",
        code: "KZN225",
        current_name: "uMngeni"
      })

    {:ok, old_version} =
      Geography.create_unit_version(%{
        unit_id: municipality.id,
        name: "uMngeni (old boundary)",
        valid_from: ~D[2016-01-01],
        valid_to: ~D[2026-01-01]
      })

    {:ok, new_version} =
      Geography.create_unit_version(%{
        unit_id: municipality.id,
        name: "uMngeni (current boundary)",
        valid_from: ~D[2026-01-01]
      })

    {:ok, _old_assignment} =
      Geography.assign_location(%{
        location_id: location.id,
        level: "municipality",
        administrative_unit_version_id: old_version.id,
        valid_from: ~D[2016-01-01],
        valid_to: ~D[2026-01-01],
        method: "manual"
      })

    {:ok, _new_assignment} =
      Geography.assign_location(%{
        location_id: location.id,
        level: "municipality",
        administrative_unit_version_id: new_version.id,
        valid_from: ~D[2026-01-01],
        method: "manual"
      })

    assert [historical] = Geography.hierarchy_as_of(location.id, ~D[2020-06-01])
    assert historical.administrative_unit_version.name == "uMngeni (old boundary)"

    assert [current] = Geography.hierarchy_as_of(location.id, ~D[2026-06-01])
    assert current.administrative_unit_version.name == "uMngeni (current boundary)"

    assert [today] = Geography.current_hierarchy(location.id)
    assert today.administrative_unit_version.name == "uMngeni (current boundary)"
  end

  test "rejects overlapping assignments at the same level" do
    {:ok, location} = Geography.create_location(%{name: "Overlap test"})

    {:ok, unit} =
      Geography.create_administrative_unit(%{
        level: "district",
        code: "DC22",
        current_name: "uMgungundlovu"
      })

    {:ok, version} =
      Geography.create_unit_version(%{
        unit_id: unit.id,
        name: "uMgungundlovu",
        valid_from: ~D[2000-01-01]
      })

    {:ok, _first} =
      Geography.assign_location(%{
        location_id: location.id,
        level: "district",
        administrative_unit_version_id: version.id,
        valid_from: ~D[2010-01-01],
        valid_to: ~D[2020-01-01],
        method: "manual"
      })

    assert {:error, changeset} =
             Geography.assign_location(%{
               location_id: location.id,
               level: "district",
               administrative_unit_version_id: version.id,
               valid_from: ~D[2019-01-01],
               valid_to: ~D[2021-01-01],
               method: "manual"
             })

    assert changeset.errors[:location_id]
  end

  test "replaces an assignment and preserves the historical one" do
    {:ok, location} = Geography.create_location(%{name: "Boundary change"})

    {:ok, unit} =
      Geography.create_administrative_unit(%{
        level: "region",
        code: "KZN",
        current_name: "KwaZulu-Natal"
      })

    {:ok, old_version} =
      Geography.create_unit_version(%{
        unit_id: unit.id,
        name: "KZN old",
        valid_from: ~D[1994-01-01]
      })

    {:ok, new_version} =
      Geography.create_unit_version(%{
        unit_id: unit.id,
        name: "KZN new",
        valid_from: ~D[2026-01-01]
      })

    {:ok, old_assignment} =
      Geography.assign_location(%{
        location_id: location.id,
        level: "region",
        administrative_unit_version_id: old_version.id,
        valid_from: ~D[1994-01-01],
        method: "manual"
      })

    assert {:ok, replacement} =
             Geography.replace_assignment(
               old_assignment,
               new_version.id,
               ~D[2026-01-01],
               %{method: "manual", source: "test"}
             )

    assert replacement.valid_from == ~D[2026-01-01]
    assert Repo.get!(Location, location.id)

    assert [historical] = Geography.hierarchy_as_of(location.id, ~D[2020-01-01])
    assert historical.administrative_unit_version.name == "KZN old"

    assert [current] = Geography.hierarchy_as_of(location.id, ~D[2026-06-01])
    assert current.administrative_unit_version.name == "KZN new"
  end
end
