defmodule CbcData.Repo.Migrations.AddDriveFileIdToStoredFiles do
  use Ecto.Migration

  def change do
    alter table(:stored_files) do
      add(:drive_file_id, :string)
    end

    create(unique_index(:stored_files, [:drive_file_id], where: "drive_file_id IS NOT NULL"))
  end
end
