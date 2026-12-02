defmodule CbcData.Repo.Migrations.AddCsvLegacyIdentifiers do
  use Ecto.Migration

  def change do
    alter table(:weeds) do
      add(:legacy_weed_id, :integer)
    end

    create(unique_index(:weeds, [:legacy_weed_id], where: "legacy_weed_id IS NOT NULL"))

    create(
      constraint(:weeds, :weeds_legacy_weed_id_nonnegative,
        check: "legacy_weed_id IS NULL OR legacy_weed_id >= 0"
      )
    )

    alter table(:implementers) do
      add(:legacy_implementer_id, :integer)
    end

    create(
      unique_index(:implementers, [:legacy_implementer_id],
        where: "legacy_implementer_id IS NOT NULL"
      )
    )

    create(
      constraint(:implementers, :implementers_legacy_implementer_id_nonnegative,
        check: "legacy_implementer_id IS NULL OR legacy_implementer_id >= 0"
      )
    )

    create(
      unique_index(:site_surveys, [:legacy_survey_id],
        name: :site_surveys_legacy_survey_id_unique_index,
        where: "legacy_survey_id IS NOT NULL"
      )
    )
  end
end
