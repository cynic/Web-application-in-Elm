defmodule CbcData.ReferenceData.Location do
  use Ecto.Schema
  import Ecto.Changeset

  schema "locations" do
    field(:name, :string)
    field(:nickname, :string)
    field(:legacy_location_id, :string)
    field(:coordinates, Geo.PostGIS.Geometry)
    field(:notes, :string)

    has_many(:sites, CbcData.ReferenceData.Site)
    has_many(:site_surveys, CbcData.Surveys.SiteSurvey)
    has_many(:hierarchy_assignments, CbcData.Geography.LocationHierarchyAssignment)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(location, attrs) do
    location
    |> cast(attrs, [:name, :nickname, :legacy_location_id, :coordinates, :notes])
    |> validate_required([:name])
  end
end

defmodule CbcData.ReferenceData.Site do
  use Ecto.Schema
  import Ecto.Changeset

  schema "sites" do
    field(:name, :string)
    field(:legacy_site_id, :string)
    field(:resolution_status, :string, default: "pending")
    field(:legacy_latitude, :float)
    field(:legacy_longitude, :float)
    field(:notes, :string)

    belongs_to(:location, CbcData.ReferenceData.Location)
    has_many(:legacy_site_refs, CbcData.ReferenceData.LegacySiteRef)
    has_many(:site_surveys, CbcData.Surveys.SiteSurvey)
    has_many(:agent_releases, CbcData.Surveys.AgentRelease)
    has_many(:site_contacts, CbcData.ReferenceData.SiteContact)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(site, attrs) do
    site
    |> cast(attrs, [
      :location_id,
      :name,
      :legacy_site_id,
      :resolution_status,
      :legacy_latitude,
      :legacy_longitude,
      :notes
    ])
    |> validate_required([:name])
    |> validate_inclusion(:resolution_status, ~w(verified pending conflict))
  end
end

defmodule CbcData.ReferenceData.LegacySiteRef do
  use Ecto.Schema
  import Ecto.Changeset

  schema "legacy_site_refs" do
    field(:legacy_site_id, :string)
    field(:source, :string)
    field(:status, :string, default: "pending")
    field(:confidence, :float)
    field(:notes, :string)

    belongs_to(:site, CbcData.ReferenceData.Site)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(ref, attrs) do
    ref
    |> cast(attrs, [:legacy_site_id, :site_id, :source, :status, :confidence, :notes])
    |> validate_required([:legacy_site_id, :site_id])
    |> validate_inclusion(:status, ~w(verified pending conflict))
    |> validate_number(:confidence, greater_than_or_equal_to: 0, less_than_or_equal_to: 1)
  end
end

defmodule CbcData.ReferenceData.Surveyor do
  use Ecto.Schema
  import Ecto.Changeset

  schema "surveyors" do
    field(:name, :string)
    field(:email, :string)
    field(:title, :string)

    has_many(:site_surveys, CbcData.Surveys.SiteSurvey)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(surveyor, attrs) do
    surveyor
    |> cast(attrs, [:name, :email, :title])
    |> validate_required([:name])
  end
end

defmodule CbcData.ReferenceData.Implementer do
  use Ecto.Schema
  import Ecto.Changeset

  schema "implementers" do
    field(:first_name, :string)
    field(:last_name, :string)
    field(:organisation, :string)
    field(:office_phone, :string)
    field(:email, :string)
    field(:address, :string)

    has_many(:agent_releases, CbcData.Surveys.AgentRelease)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(implementer, attrs) do
    implementer
    |> cast(attrs, [
      :first_name,
      :last_name,
      :organisation,
      :office_phone,
      :email,
      :address
    ])
  end
end

defmodule CbcData.ReferenceData.RearingEntity do
  use Ecto.Schema
  import Ecto.Changeset

  schema "rearing_entities" do
    field(:entity_name, :string)

    has_many(:agent_releases, CbcData.Surveys.AgentRelease)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(entity, attrs) do
    entity
    |> cast(attrs, [:entity_name])
    |> validate_required([:entity_name])
  end
end

defmodule CbcData.ReferenceData.Program do
  use Ecto.Schema
  import Ecto.Changeset

  schema "programs" do
    field(:kind, :string)
    field(:code, :string)
    field(:name, :string)
    field(:description, :string)

    has_many(:site_survey_programs, CbcData.Surveys.SiteSurveyProgram)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(program, attrs) do
    program
    |> cast(attrs, [:kind, :code, :name, :description])
    |> validate_required([:kind, :name])
    |> validate_inclusion(:kind, ~w(program bar))
  end
end

defmodule CbcData.ReferenceData.Weed do
  use Ecto.Schema
  import Ecto.Changeset

  schema "weeds" do
    field(:common_name, :string)
    field(:scientific_name, :string)

    has_many(:weed_surveys, CbcData.Surveys.WeedSurvey)
    has_many(:coverage_estimates, CbcData.Surveys.CoverageEstimate)
    has_many(:other_weeds_present, CbcData.Surveys.OtherWeedPresent)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(weed, attrs) do
    weed
    |> cast(attrs, [:common_name, :scientific_name])
  end
end

defmodule CbcData.ReferenceData.Agent do
  use Ecto.Schema
  import Ecto.Changeset

  schema "agents" do
    field(:common_name, :string)
    field(:scientific_name, :string)

    has_many(:agent_releases, CbcData.Surveys.AgentRelease)
    has_many(:site_survey_agents, CbcData.Surveys.SiteSurveyAgent)
    has_many(:moth_observations, CbcData.Surveys.MothObservation)
    has_many(:weevil_observations, CbcData.Surveys.WeevilObservation)
    has_many(:mite_observations, CbcData.Surveys.MiteObservation)
    has_many(:mirid_observations, CbcData.Surveys.MiridObservation)
    has_many(:pathogen_observations, CbcData.Surveys.PathogenObservation)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(agent, attrs) do
    agent
    |> cast(attrs, [:common_name, :scientific_name])
  end
end

defmodule CbcData.ReferenceData.PlantPhenostage do
  use Ecto.Schema
  import Ecto.Changeset

  schema "plant_phenostages" do
    field(:code, :string)
    field(:classification, :string)
    field(:description, :string)

    has_many(:plant_observations, CbcData.Surveys.PlantObservation,
      foreign_key: :plants_phenostage_id
    )

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(stage, attrs) do
    stage
    |> cast(attrs, [:code, :classification, :description])
    |> validate_required([:code])
  end
end

defmodule CbcData.ReferenceData.LeafDamageScale do
  use Ecto.Schema
  import Ecto.Changeset

  schema "leaf_damage_scales" do
    field(:code, :string)
    field(:description, :string)

    has_many(:mite_observations, CbcData.Surveys.MiteObservation)
    has_many(:mirid_observations, CbcData.Surveys.MiridObservation)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(scale, attrs) do
    scale
    |> cast(attrs, [:code, :description])
    |> validate_required([:code])
  end
end

defmodule CbcData.ReferenceData.SiteContact do
  use Ecto.Schema
  import Ecto.Changeset

  schema "site_contacts" do
    field(:first_name, :string)
    field(:last_name, :string)
    field(:organisation, :string)
    field(:office_phone, :string)
    field(:email, :string)
    field(:address, :string)

    belongs_to(:site, CbcData.ReferenceData.Site)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(contact, attrs) do
    contact
    |> cast(attrs, [
      :site_id,
      :first_name,
      :last_name,
      :organisation,
      :office_phone,
      :email,
      :address
    ])
  end
end
