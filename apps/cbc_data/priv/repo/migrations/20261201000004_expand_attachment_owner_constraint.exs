defmodule CbcData.Repo.Migrations.ExpandAttachmentOwnerConstraint do
  use Ecto.Migration

  def change do
    execute(
      "ALTER TABLE attachments DROP CONSTRAINT attachments_single_owner",
      """
      ALTER TABLE attachments
      ADD CONSTRAINT attachments_single_owner
      CHECK (
        (site_survey_id IS NOT NULL)::int +
        (agent_release_id IS NOT NULL)::int = 1
      )
      """
    )

    create(
      constraint(:attachments, :attachments_single_owner,
        check:
          "(site_survey_id IS NOT NULL)::int + " <>
            "(site_inspection_id IS NOT NULL)::int + " <>
            "(agent_release_id IS NOT NULL)::int = 1"
      )
    )
  end
end
