defmodule CbcData.Import.Batch do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(pending running completed failed)

  schema "import_batches" do
    field(:filename, :string)
    field(:actor_email, :string)
    field(:status, :string, default: "pending")
    field(:counts, :map, default: %{})
    field(:errors, :map, default: %{})
    field(:started_at, :utc_datetime_usec)
    field(:finished_at, :utc_datetime_usec)

    has_many(:staged_records, CbcData.Import.StagedRecord, foreign_key: :import_batch_id)

    timestamps(type: :utc_datetime_usec)
  end

  def statuses, do: @statuses

  def changeset(batch, attrs) do
    batch
    |> cast(attrs, [
      :filename,
      :actor_email,
      :status,
      :counts,
      :errors,
      :started_at,
      :finished_at
    ])
    |> validate_required([:filename, :status])
    |> validate_inclusion(:status, @statuses)
  end
end

defmodule CbcData.Import.StagedRecord do
  use Ecto.Schema
  import Ecto.Changeset

  @statuses ~w(pending imported quarantined failed)

  schema "staged_records" do
    field(:sheet, :string)
    field(:collection, :string)
    field(:row_number, :integer)
    field(:status, :string, default: "pending")
    field(:raw, :map, default: %{})
    field(:error, :string)

    belongs_to(:import_batch, CbcData.Import.Batch)

    timestamps(type: :utc_datetime_usec)
  end

  def statuses, do: @statuses

  def changeset(record, attrs) do
    record
    |> cast(attrs, [
      :import_batch_id,
      :sheet,
      :collection,
      :row_number,
      :status,
      :raw,
      :error
    ])
    |> validate_required([:import_batch_id, :sheet, :collection, :row_number, :status])
    |> validate_number(:row_number, greater_than: 1)
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:import_batch_id)
    |> unique_constraint([:import_batch_id, :sheet, :row_number])
  end
end
