defmodule CbcData.ReferenceData do
  @moduledoc """
  Write helpers for small reference tables (weeds, agents, programmes, etc.).
  """

  alias CbcData.Audit
  alias CbcData.Repo

  @reference_schemas [
    CbcData.ReferenceData.Surveyor,
    CbcData.ReferenceData.Implementer,
    CbcData.ReferenceData.RearingEntity,
    CbcData.ReferenceData.Program,
    CbcData.ReferenceData.SurveyProtocol,
    CbcData.ReferenceData.Weed,
    CbcData.ReferenceData.WeedAlias,
    CbcData.ReferenceData.Agent,
    CbcData.ReferenceData.AgentAlias,
    CbcData.ReferenceData.PlantPhenostage,
    CbcData.ReferenceData.LeafDamageScale,
    CbcData.ReferenceData.SiteContact
  ]

  def create(schema, attrs, audit \\ %{}) when schema in @reference_schemas do
    changeset = schema.changeset(struct(schema), attrs)

    Ecto.Multi.new()
    |> Ecto.Multi.insert(:entity, changeset)
    |> Audit.multi(:entity, audit_for(schema, audit))
    |> Repo.transaction()
    |> unwrap()
  end

  defp audit_for(schema, audit) do
    audit
    |> Map.put_new(:source, "web")
    |> Map.put_new(:action, "insert")
    |> Map.put(:entity_type, entity_type(schema))
  end

  defp entity_type(schema) do
    schema
    |> Module.split()
    |> List.last()
    |> Macro.underscore()
  end

  defp unwrap({:ok, %{entity: entity}}), do: {:ok, entity}
  defp unwrap({:error, _step, changeset, _changes}), do: {:error, changeset}
end
