defmodule CbcData.Application do
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children =
      if Application.get_env(:cbc_data, :backend, :mongo) == :sql do
        [CbcData.Repo]
      else
        []
      end

    opts = [strategy: :one_for_one, name: CbcData.Supervisor]
    Supervisor.start_link(children, opts)
  end
end
