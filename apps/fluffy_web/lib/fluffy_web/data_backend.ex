defmodule FluffyWeb.DataBackend do
  @moduledoc """
  Selects the SQL compatibility layer or the legacy MongoDB backend.
  """

  def sql? do
    Application.get_env(:cbc_data, :backend, :mongo) == :sql
  end

  def mongo?, do: not sql?()
end
