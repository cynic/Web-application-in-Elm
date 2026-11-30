defmodule CbcData.Repo.Migrations.AddSurveyTypeAndAgents do
  use Ecto.Migration

  def change do
    alter table(:site_surveys) do
      add(:survey_type, :string)
    end

    create table(:site_survey_agents) do
      add(:site_survey_id, references(:site_surveys, on_delete: :delete_all), null: false)
      add(:agent_id, references(:agents, on_delete: :restrict), null: false)
      add(:kind, :string, null: false, default: "control")
      add(:notes, :text)
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:site_survey_agents, [:site_survey_id, :agent_id, :kind]))
    create(index(:site_survey_agents, [:agent_id]))

    create(
      constraint(:site_survey_agents, :site_survey_agents_kind_valid,
        check: "kind IN ('control', 'observed')"
      )
    )
  end
end
