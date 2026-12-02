defmodule CbcData.Repo.Migrations.CreateImportStaging do
  use Ecto.Migration

  def change do
    create table(:import_batches) do
      add(:filename, :text, null: false)
      add(:actor_email, :text)
      add(:status, :string, null: false, default: "pending")
      add(:counts, :map, null: false, default: %{})
      add(:errors, :map, null: false, default: %{})
      add(:started_at, :utc_datetime_usec)
      add(:finished_at, :utc_datetime_usec)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:import_batches, [:status]))
    create(index(:import_batches, [:inserted_at]))

    create table(:staged_records) do
      add(:import_batch_id, references(:import_batches, on_delete: :delete_all), null: false)
      add(:sheet, :text, null: false)
      add(:collection, :text, null: false)
      add(:row_number, :integer, null: false)
      add(:status, :string, null: false, default: "pending")
      add(:raw, :map, null: false, default: %{})
      add(:error, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:staged_records, [:import_batch_id, :sheet, :row_number]))
    create(index(:staged_records, [:import_batch_id, :sheet]))
    create(index(:staged_records, [:status]))
  end
end
