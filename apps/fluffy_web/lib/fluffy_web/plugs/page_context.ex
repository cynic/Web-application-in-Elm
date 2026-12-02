defmodule FluffyWeb.Plugs.PageContext do
  @moduledoc """
  Adds the session-backed values needed by the root layout to every browser
  request. Keeping these assignments in one place ensures navigation reflects
  the signed-in user's role on every page, not just pages that set them
  individually.
  """

  import Plug.Conn

  def init(opts), do: opts

  def call(conn, _opts) do
    profile = get_session(conn, :profile)
    role = get_session(conn, :role)

    conn
    |> assign(:profile, profile)
    |> assign(:role, role)
    |> assign(:is_admin, role == "admin")
    |> assign(:oauth_url, "/auth/google")
    |> assign(:current_path, conn.request_path)
  end
end
