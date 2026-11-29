defmodule CbcData.Repo.Migrations.CreateFilesAndAudit do
  use Ecto.Migration

  def change do
    create table(:stored_files) do
      add(:filename, :text, null: false)
      add(:content_type, :text)
      add(:byte_size, :bigint, null: false)
      add(:sha256, :string, null: false)
      add(:storage_key, :text, null: false)
      add(:kind, :string, null: false, default: "other")
      timestamps(type: :utc_datetime_usec)
    end

    create(unique_index(:stored_files, [:storage_key]))
    create(index(:stored_files, [:sha256]))
    create(constraint(:stored_files, :stored_files_size_nonnegative, check: "byte_size >= 0"))

    create(
      constraint(:stored_files, :stored_files_sha256_length, check: "char_length(sha256) = 64")
    )

    create(
      constraint(:stored_files, :stored_files_kind_valid,
        check: "kind IN ('photo', 'publication', 'other')"
      )
    )

    create table(:attachments) do
      add(:stored_file_id, references(:stored_files, on_delete: :delete_all), null: false)
      add(:site_survey_id, references(:site_surveys, on_delete: :delete_all))
      add(:agent_release_id, references(:agent_releases, on_delete: :delete_all))
      add(:kind, :string, null: false)
      add(:position, :integer, null: false, default: 0)
      timestamps(type: :utc_datetime_usec)
    end

    create(index(:attachments, [:stored_file_id]))
    create(index(:attachments, [:site_survey_id]))
    create(index(:attachments, [:agent_release_id]))

    create(
      constraint(:attachments, :attachments_kind_valid, check: "kind IN ('photo', 'publication')")
    )

    create(constraint(:attachments, :attachments_position_nonnegative, check: "position >= 0"))

    create(
      constraint(:attachments, :attachments_single_owner,
        check: "(site_survey_id IS NOT NULL)::int + (agent_release_id IS NOT NULL)::int = 1"
      )
    )

    create(
      unique_index(:attachments, [:stored_file_id, :site_survey_id, :kind],
        where: "site_survey_id IS NOT NULL"
      )
    )

    create(
      unique_index(:attachments, [:stored_file_id, :agent_release_id, :kind],
        where: "agent_release_id IS NOT NULL"
      )
    )

    create table(:audit_events) do
      add(:occurred_at, :utc_datetime_usec, null: false, default: fragment("now()"))
      add(:actor_email, :text)
      add(:actor_role, :text)
      add(:source, :string, null: false)
      add(:action, :string, null: false)
      add(:entity_type, :string, null: false)
      add(:entity_id, :text)
      add(:changes, :map, null: false, default: %{})
      add(:metadata, :map, null: false, default: %{})
    end

    create(index(:audit_events, [:occurred_at]))
    create(index(:audit_events, [:entity_type, :entity_id]))
    create(index(:audit_events, [:actor_email]))
    create(index(:audit_events, [:source]))

    execute(
      """
      CREATE FUNCTION cbc_audit_events_immutable()
      RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'audit_events is append-only';
      END;
      $$ LANGUAGE plpgsql
      """,
      "DROP FUNCTION IF EXISTS cbc_audit_events_immutable()"
    )

    execute(
      """
      CREATE TRIGGER cbc_audit_events_immutable_trigger
      BEFORE UPDATE OR DELETE ON audit_events
      FOR EACH ROW EXECUTE FUNCTION cbc_audit_events_immutable()
      """,
      "DROP TRIGGER IF EXISTS cbc_audit_events_immutable_trigger ON audit_events"
    )
  end
end
