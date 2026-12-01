defmodule CbcData.Repo.Migrations.AddSiteInspectionWeedLegacyId do
  use Ecto.Migration

  def change do
    alter table(:site_inspection_weeds) do
      add(:legacy_inspection_weed_id, :integer)
    end

    create(
      unique_index(:site_inspection_weeds, [:legacy_inspection_weed_id],
        where: "legacy_inspection_weed_id IS NOT NULL"
      )
    )

    create(
      constraint(
        :site_inspection_weeds,
        :site_inspection_weeds_legacy_inspection_weed_id_nonnegative,
        check: "legacy_inspection_weed_id IS NULL OR legacy_inspection_weed_id >= 0"
      )
    )
  end
end
