defmodule CbcData.Audit.Event do
  use Ecto.Schema
  import Ecto.Changeset

  @actions ~w(insert update delete approve)
  @sources ~w(web import etl system)

  schema "audit_events" do
    field(:occurred_at, :utc_datetime_usec)
    field(:actor_email, :string)
    field(:actor_role, :string)
    field(:source, :string)
    field(:action, :string)
    field(:entity_type, :string)
    field(:entity_id, :string)
    field(:changes, :map, default: %{})
    field(:metadata, :map, default: %{})
  end

  def actions, do: @actions
  def sources, do: @sources

  def changeset(event, attrs) do
    event
    |> cast(attrs, [
      :occurred_at,
      :actor_email,
      :actor_role,
      :source,
      :action,
      :entity_type,
      :entity_id,
      :changes,
      :metadata
    ])
    |> validate_required([:source, :action, :entity_type])
    |> validate_inclusion(:action, @actions)
    |> validate_inclusion(:source, @sources)
  end
end
