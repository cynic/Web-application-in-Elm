defmodule CbcData.ReferenceData.SurveyProtocol do
  use Ecto.Schema
  import Ecto.Changeset

  @kinds ~w(weed agent)

  schema "survey_protocols" do
    field(:code, :string)
    field(:name, :string)
    field(:form_key, :string)
    field(:kind, :string)
    field(:description, :string)
    field(:active, :boolean, default: true)

    has_many(:weeds, CbcData.ReferenceData.Weed)
    has_many(:agents, CbcData.ReferenceData.Agent, foreign_key: :observation_protocol_id)

    timestamps(type: :utc_datetime_usec)
  end

  def kinds, do: @kinds

  def changeset(protocol, attrs) do
    protocol
    |> cast(attrs, [:code, :name, :form_key, :kind, :description, :active])
    |> validate_required([:code, :name, :form_key, :kind])
    |> validate_inclusion(:kind, @kinds)
    |> unique_constraint(:code)
  end
end
