defmodule CbcData.AuditTest do
  use CbcData.DataCase, async: true

  alias CbcData.Audit
  alias CbcData.Geography

  test "records writes and prevents mutation" do
    {:ok, location} = Geography.create_location(%{name: "Audited location"})

    assert [event] = Audit.list_events()
    assert event.action == "insert"
    assert event.entity_type == "location"
    assert event.entity_id == to_string(location.id)
    assert event.source == "web"

    assert_raise Postgrex.Error, ~r/audit_events is append-only/, fn ->
      event
      |> Ecto.Changeset.change(action: "delete")
      |> Repo.update!()
    end
  end

  test "records explicit audit metadata" do
    assert {:ok, event} =
             Audit.record(%{
               actor_email: "etl@example.com",
               source: "etl",
               action: "insert",
               entity_type: "site_survey",
               entity_id: "123",
               changes: %{"field" => "value"},
               metadata: %{"batch" => "test"}
             })

    assert event.actor_email == "etl@example.com"
    assert event.source == "etl"
    assert event.changes == %{"field" => "value"}
  end
end
