defmodule CbcData.Geography.AdministrativeUnit do
  use Ecto.Schema
  import Ecto.Changeset

  @levels ~w(continent country region district municipality)

  schema "administrative_units" do
    field(:level, :string)
    field(:code, :string)
    field(:current_name, :string)

    has_many(:versions, CbcData.Geography.AdministrativeUnitVersion, foreign_key: :unit_id)

    timestamps(type: :utc_datetime_usec)
  end

  def levels, do: @levels

  def changeset(unit, attrs) do
    unit
    |> cast(attrs, [:level, :code, :current_name])
    |> validate_required([:level, :current_name])
    |> validate_inclusion(:level, @levels)
  end
end

defmodule CbcData.Geography.AdministrativeUnitVersion do
  use Ecto.Schema
  import Ecto.Changeset

  schema "administrative_unit_versions" do
    field(:name, :string)
    field(:valid_from, :date)
    field(:valid_to, :date)
    field(:boundary, Geo.PostGIS.Geometry)
    field(:source, :string)
    field(:notes, :string)

    belongs_to(:unit, CbcData.Geography.AdministrativeUnit)

    belongs_to(:parent_unit_version, CbcData.Geography.AdministrativeUnitVersion,
      foreign_key: :parent_unit_version_id
    )

    has_many(:child_versions, CbcData.Geography.AdministrativeUnitVersion,
      foreign_key: :parent_unit_version_id
    )

    has_many(:location_assignments, CbcData.Geography.LocationHierarchyAssignment,
      foreign_key: :administrative_unit_version_id
    )

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(version, attrs) do
    version
    |> cast(attrs, [
      :unit_id,
      :name,
      :valid_from,
      :valid_to,
      :boundary,
      :parent_unit_version_id,
      :source,
      :notes
    ])
    |> validate_required([:unit_id, :name, :valid_from])
    |> validate_validity()
  end

  defp validate_validity(changeset) do
    valid_from = get_field(changeset, :valid_from)
    valid_to = get_field(changeset, :valid_to)

    if match?(%Date{}, valid_from) and match?(%Date{}, valid_to) and
         Date.compare(valid_to, valid_from) != :gt do
      add_error(changeset, :valid_to, "must be after valid_from")
    else
      changeset
    end
  end
end

defmodule CbcData.Geography.LocationHierarchyAssignment do
  use Ecto.Schema
  import Ecto.Changeset

  @levels ~w(continent country region district municipality)
  @methods ~w(legacy manual spatial)

  schema "location_hierarchy_assignments" do
    field(:level, :string)
    field(:valid_from, :date)
    field(:valid_to, :date)
    field(:method, :string, default: "manual")
    field(:confidence, :float)
    field(:source, :string)
    field(:notes, :string)

    belongs_to(:location, CbcData.ReferenceData.Location)

    belongs_to(
      :administrative_unit_version,
      CbcData.Geography.AdministrativeUnitVersion
    )

    timestamps(type: :utc_datetime_usec)
  end

  def levels, do: @levels
  def methods, do: @methods

  def changeset(assignment, attrs) do
    assignment
    |> cast(attrs, [
      :location_id,
      :level,
      :administrative_unit_version_id,
      :valid_from,
      :valid_to,
      :method,
      :confidence,
      :source,
      :notes
    ])
    |> validate_required([
      :location_id,
      :level,
      :administrative_unit_version_id,
      :valid_from,
      :method
    ])
    |> validate_inclusion(:level, @levels)
    |> validate_inclusion(:method, @methods)
    |> validate_number(:confidence, greater_than_or_equal_to: 0, less_than_or_equal_to: 1)
    |> validate_validity()
    |> foreign_key_constraint(:location_id)
    |> foreign_key_constraint(:administrative_unit_version_id)
    |> exclusion_constraint(:location_id, name: :location_hierarchy_assignments_no_overlap)
  end

  defp validate_validity(changeset) do
    valid_from = get_field(changeset, :valid_from)
    valid_to = get_field(changeset, :valid_to)

    if match?(%Date{}, valid_from) and match?(%Date{}, valid_to) and
         Date.compare(valid_to, valid_from) != :gt do
      add_error(changeset, :valid_to, "must be after valid_from")
    else
      changeset
    end
  end
end
