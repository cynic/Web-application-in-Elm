defmodule CbcData.Files.StoredFile do
  use Ecto.Schema
  import Ecto.Changeset

  @kinds ~w(photo publication other)

  schema "stored_files" do
    field(:filename, :string)
    field(:content_type, :string)
    field(:byte_size, :integer)
    field(:sha256, :string)
    field(:storage_key, :string)
    field(:kind, :string, default: "other")
    field(:caption, :string)
    field(:source_path, :string)
    field(:drive_file_id, :string)

    has_many(:attachments, CbcData.Files.Attachment)

    timestamps(type: :utc_datetime_usec)
  end

  def kinds, do: @kinds

  def changeset(file, attrs) do
    file
    |> cast(attrs, [
      :filename,
      :content_type,
      :byte_size,
      :sha256,
      :storage_key,
      :kind,
      :caption,
      :source_path,
      :drive_file_id
    ])
    |> validate_required([:filename, :byte_size, :sha256, :storage_key, :kind])
    |> validate_number(:byte_size, greater_than_or_equal_to: 0)
    |> validate_length(:sha256, is: 64)
    |> validate_inclusion(:kind, @kinds)
    |> unique_constraint(:storage_key)
    |> unique_constraint(:drive_file_id)
  end
end

defmodule CbcData.Files.Attachment do
  use Ecto.Schema
  import Ecto.Changeset

  @kinds ~w(photo publication)

  schema "attachments" do
    field(:kind, :string)
    field(:position, :integer, default: 0)
    field(:legacy_image_number, :integer)

    belongs_to(:stored_file, CbcData.Files.StoredFile)
    belongs_to(:site_survey, CbcData.Surveys.SiteSurvey)
    belongs_to(:site_inspection, CbcData.Surveys.SiteInspection)
    belongs_to(:agent_release, CbcData.Surveys.AgentRelease)

    timestamps(type: :utc_datetime_usec)
  end

  def kinds, do: @kinds

  def changeset(attachment, attrs) do
    attachment
    |> cast(attrs, [
      :stored_file_id,
      :site_survey_id,
      :site_inspection_id,
      :agent_release_id,
      :kind,
      :position,
      :legacy_image_number
    ])
    |> validate_required([:stored_file_id, :kind])
    |> validate_inclusion(:kind, @kinds)
    |> validate_number(:position, greater_than_or_equal_to: 0)
    |> validate_number(:legacy_image_number, greater_than_or_equal_to: 0)
    |> validate_single_owner()
    |> foreign_key_constraint(:stored_file_id)
    |> foreign_key_constraint(:site_survey_id)
    |> foreign_key_constraint(:site_inspection_id)
    |> foreign_key_constraint(:agent_release_id)
    |> unique_constraint([:stored_file_id, :site_survey_id, :kind])
    |> unique_constraint([:stored_file_id, :site_inspection_id, :kind])
    |> unique_constraint([:stored_file_id, :agent_release_id, :kind])
  end

  defp validate_single_owner(changeset) do
    owners =
      [:site_survey_id, :site_inspection_id, :agent_release_id]
      |> Enum.count(&(not is_nil(get_field(changeset, &1))))

    if owners == 1 do
      changeset
    else
      add_error(changeset, :site_survey_id, "exactly one attachment owner is required")
    end
  end
end
