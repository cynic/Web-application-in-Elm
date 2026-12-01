defmodule CbcData.Repo.Migrations.AddAgentCodesAndLegacyLinks do
  use Ecto.Migration

  def change do
    alter table(:agents) do
      add(:code, :string)
      add(:legacy_control_agent_id, :integer)
    end

    create(unique_index(:agents, [:code], where: "code IS NOT NULL"))

    create(
      unique_index(:agents, [:legacy_control_agent_id],
        where: "legacy_control_agent_id IS NOT NULL"
      )
    )

    create(
      constraint(:agents, :agents_legacy_control_agent_id_nonnegative,
        check: "legacy_control_agent_id IS NULL OR legacy_control_agent_id >= 0"
      )
    )

    alter table(:sites) do
      add(:legacy_country_id, :string)
      add(:legacy_region_id, :string)
      add(:legacy_municipality_id, :string)
      add(:qdgc, :string)
    end

    alter table(:weed_survey_agents) do
      add(:legacy_swaid, :integer)
    end

    create(unique_index(:weed_survey_agents, [:legacy_swaid], where: "legacy_swaid IS NOT NULL"))

    create(
      constraint(:weed_survey_agents, :weed_survey_agents_legacy_swaid_nonnegative,
        check: "legacy_swaid IS NULL OR legacy_swaid >= 0"
      )
    )

    alter table(:site_survey_agents) do
      add(:legacy_link_id, :integer)
    end

    create(
      unique_index(:site_survey_agents, [:legacy_link_id], where: "legacy_link_id IS NOT NULL")
    )

    create(
      constraint(:site_survey_agents, :site_survey_agents_legacy_link_id_nonnegative,
        check: "legacy_link_id IS NULL OR legacy_link_id >= 0"
      )
    )
  end
end
