defmodule CbcData.Repo.Migrations.AddAttachmentOwnersAndPlantNumbers do
  use Ecto.Migration

  def change do
    alter table(:attachments) do
      add(:site_inspection_id, references(:site_inspections, on_delete: :nilify_all))
    end

    create(index(:attachments, [:site_inspection_id]))

    create(
      unique_index(:attachments, [:stored_file_id, :site_inspection_id, :kind],
        where: "site_inspection_id IS NOT NULL"
      )
    )

    alter table(:plant_observations) do
      add(:plant_number, :integer)
    end

    create(
      constraint(:plant_observations, :plant_observations_plant_number,
        check: "plant_number IS NULL OR plant_number > 0"
      )
    )
  end
end
