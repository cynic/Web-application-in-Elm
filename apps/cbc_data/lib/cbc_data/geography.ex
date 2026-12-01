defmodule CbcData.Geography do
  @moduledoc """
  Locations, sites, and time-aware administrative hierarchy assignments.

  `valid_to == nil` means "to present". A hierarchy change closes the old
  assignment and inserts a new one; historical surveys continue to resolve
  against the old assignment.
  """

  import Ecto.Query

  alias CbcData.Audit
  alias CbcData.Geography.AdministrativeUnit
  alias CbcData.Geography.AdministrativeUnitVersion
  alias CbcData.Geography.LocationHierarchyAssignment
  alias CbcData.ReferenceData.Location
  alias CbcData.ReferenceData.Site
  alias CbcData.Repo

  def create_location(attrs, audit \\ %{}) do
    insert_one(:location, Location.changeset(%Location{}, attrs), audit, "location")
  end

  def create_site(attrs, audit \\ %{}) do
    insert_one(:site, Site.changeset(%Site{}, attrs), audit, "site")
  end

  def update_location(%Location{} = location, attrs, audit \\ %{}) do
    Ecto.Multi.new()
    |> Ecto.Multi.update(:location, Location.changeset(location, attrs))
    |> Audit.multi(
      :location,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put(:action, "update")
      |> Map.put(:entity_type, "location")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{location: updated}} -> {:ok, updated}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def update_site(%Site{} = site, attrs, audit \\ %{}) do
    Ecto.Multi.new()
    |> Ecto.Multi.update(:site, Site.changeset(site, attrs))
    |> Audit.multi(
      :site,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put(:action, "update")
      |> Map.put(:entity_type, "site")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{site: updated}} -> {:ok, updated}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def create_administrative_unit(attrs, audit \\ %{}) do
    insert_one(
      :administrative_unit,
      AdministrativeUnit.changeset(%AdministrativeUnit{}, attrs),
      audit,
      "administrative_unit"
    )
  end

  def create_unit_version(attrs, audit \\ %{}) do
    insert_one(
      :administrative_unit_version,
      AdministrativeUnitVersion.changeset(%AdministrativeUnitVersion{}, attrs),
      audit,
      "administrative_unit_version"
    )
  end

  def assign_location(attrs, audit \\ %{}) do
    insert_one(
      :location_hierarchy_assignment,
      LocationHierarchyAssignment.changeset(%LocationHierarchyAssignment{}, attrs),
      audit,
      "location_hierarchy_assignment"
    )
  end

  @doc """
  Closes an existing assignment at `change_date` and opens a replacement.

  Both changes and their audit rows are committed together.
  """
  def replace_assignment(
        %LocationHierarchyAssignment{} = old,
        replacement_unit_version_id,
        %Date{} = change_date,
        attrs \\ %{},
        audit \\ %{}
      ) do
    attrs = Map.new(attrs)

    new_attrs = %{
      location_id: old.location_id,
      level: old.level,
      administrative_unit_version_id: replacement_unit_version_id,
      valid_from: change_date,
      method: Map.get(attrs, :method, "manual"),
      confidence: Map.get(attrs, :confidence),
      source: Map.get(attrs, :source),
      notes: Map.get(attrs, :notes)
    }

    common_audit =
      audit
      |> Map.put_new(:source, "web")

    Ecto.Multi.new()
    |> Ecto.Multi.update(
      :old_assignment,
      LocationHierarchyAssignment.changeset(old, %{valid_to: change_date})
    )
    |> Ecto.Multi.insert(
      :new_assignment,
      LocationHierarchyAssignment.changeset(%LocationHierarchyAssignment{}, new_attrs)
    )
    |> Audit.multi(
      :old_assignment,
      common_audit
      |> Map.put(:action, "update")
      |> Map.put(:entity_type, "location_hierarchy_assignment")
    )
    |> Audit.multi(
      :new_assignment,
      common_audit
      |> Map.put(:action, "insert")
      |> Map.put(:entity_type, "location_hierarchy_assignment")
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{new_assignment: assignment}} -> {:ok, assignment}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end

  def hierarchy_as_of(location_id, %Date{} = date) do
    LocationHierarchyAssignment
    |> where(
      [a],
      a.location_id == ^location_id and
        a.valid_from <= ^date and
        (is_nil(a.valid_to) or a.valid_to > ^date)
    )
    |> preload(administrative_unit_version: :unit)
    |> order_by([a], asc: a.level)
    |> Repo.all()
  end

  def current_hierarchy(location_id) do
    hierarchy_as_of(location_id, Date.utc_today())
  end

  defp insert_one(key, changeset, audit, entity_type) do
    Ecto.Multi.new()
    |> Ecto.Multi.insert(key, changeset)
    |> Audit.multi(
      key,
      audit
      |> Map.put_new(:source, "web")
      |> Map.put_new(:action, "insert")
      |> Map.put(:entity_type, entity_type)
    )
    |> Repo.transaction()
    |> case do
      {:ok, %{^key => entity}} -> {:ok, entity}
      {:error, _step, changeset, _changes} -> {:error, changeset}
    end
  end
end
