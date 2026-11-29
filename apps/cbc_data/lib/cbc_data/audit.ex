defmodule CbcData.Audit do
  @moduledoc """
  Append-only audit trail for every write made through the data layer.

  `record/1` writes a standalone event. `multi/3` adds an event to an
  `Ecto.Multi` so the audited change and its audit row commit atomically.
  """

  alias CbcData.Audit.Event
  alias CbcData.Repo

  def record(attrs) do
    attrs = normalize(attrs)

    %Event{}
    |> Event.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Adds an audit event named after the Multi key that produced the entity.

  The audit row receives `entity_id` from the inserted/updated struct.
  """
  def multi(%Ecto.Multi{} = multi, key, attrs) when is_atom(key) do
    attrs = normalize(attrs)

    Ecto.Multi.insert(multi, :"audit_#{key}", fn %{^key => entity} ->
      Event.changeset(
        %Event{},
        attrs
        |> Map.put_new(:occurred_at, DateTime.utc_now() |> DateTime.truncate(:microsecond))
        |> Map.put(:entity_id, to_string(entity.id))
      )
    end)
  end

  def list_events(limit \\ 100) do
    import Ecto.Query, only: [from: 2]

    Repo.all(
      from(event in Event,
        order_by: [desc: event.occurred_at, desc: event.id],
        limit: ^limit
      )
    )
  end

  defp normalize(attrs) when is_list(attrs), do: Map.new(attrs)
  defp normalize(attrs) when is_map(attrs), do: attrs
end
