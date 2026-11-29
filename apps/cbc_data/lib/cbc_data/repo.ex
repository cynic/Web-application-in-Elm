defmodule CbcData.Repo do
  use Ecto.Repo,
    otp_app: :cbc_data,
    adapter: Ecto.Adapters.Postgres
end
