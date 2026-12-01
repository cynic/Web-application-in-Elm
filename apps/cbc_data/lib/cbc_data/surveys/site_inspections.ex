defmodule CbcData.Surveys.SiteInspection do
  use Ecto.Schema
  import Ecto.Changeset

  schema "site_inspections" do
    field(:legacy_site_id, :string)
    field(:legacy_inspection_id, :string)
    field(:inspected_on, :date)
    field(:comments, :string)

    belongs_to(:site, CbcData.ReferenceData.Site)
    has_many(:site_inspection_weeds, CbcData.Surveys.SiteInspectionWeed)
    has_many(:attachments, CbcData.Files.Attachment)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(inspection, attrs) do
    inspection
    |> cast(attrs, [
      :site_id,
      :legacy_site_id,
      :legacy_inspection_id,
      :inspected_on,
      :comments
    ])
    |> validate_site_reference()
    |> foreign_key_constraint(:site_id)
    |> unique_constraint(:legacy_inspection_id)
  end

  defp validate_site_reference(changeset) do
    if is_nil(get_field(changeset, :site_id)) and
         is_nil(get_field(changeset, :legacy_site_id)) do
      add_error(changeset, :site_id, "site_id or legacy_site_id is required")
    else
      changeset
    end
  end
end

defmodule CbcData.Surveys.SiteInspectionWeed do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(present absent not_recorded)

  schema "site_inspection_weeds" do
    field(:status, :string, default: "not_recorded")
    field(:notes, :string)
    field(:legacy_inspection_weed_id, :integer)

    belongs_to(:site_inspection, CbcData.Surveys.SiteInspection)
    belongs_to(:weed, CbcData.ReferenceData.Weed)

    timestamps(type: :utc_datetime_usec)
  end

  def statuses, do: @statuses

  def changeset(observation, attrs) do
    observation
    |> cast(attrs, [
      :site_inspection_id,
      :weed_id,
      :status,
      :notes,
      :legacy_inspection_weed_id
    ])
    |> validate_required([:site_inspection_id, :weed_id, :status])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:legacy_inspection_weed_id, greater_than_or_equal_to: 0)
    |> foreign_key_constraint(:site_inspection_id)
    |> foreign_key_constraint(:weed_id)
    |> unique_constraint([:site_inspection_id, :weed_id])
    |> unique_constraint(:legacy_inspection_weed_id)
  end
end
