defmodule CbcData.DataCase do
  use ExUnit.CaseTemplate

  using do
    quote do
      alias CbcData.Repo

      import Ecto
      import Ecto.Query
      import CbcData.DataCase
    end
  end

  setup tags do
    pid = Ecto.Adapters.SQL.Sandbox.start_owner!(CbcData.Repo, shared: not tags[:async])
    on_exit(fn -> Ecto.Adapters.SQL.Sandbox.stop_owner(pid) end)
    :ok
  end
end
