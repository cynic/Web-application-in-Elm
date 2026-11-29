defmodule FluffyWeb.GoogleAuthControllerTest do
  use FluffyWeb.ConnCase, async: true

  @moduletag :capture_log

  alias FluffyWeb.GoogleAuthController

  defp auth(email, email_verified) do
    %Ueberauth.Auth{
      uid: email,
      provider: :google,
      strategy: Ueberauth.Strategy.Oidcc,
      info: %Ueberauth.Auth.Info{
        email: email,
        name: "Test User",
        first_name: "Test",
        last_name: "User",
        image: "https://example.com/avatar.png"
      },
      extra: %Ueberauth.Auth.Extra{
        raw_info: %UeberauthOidcc.RawInfo{
          claims: %{
            "email_verified" => email_verified,
            "locale" => "en",
            "hd" => "ru.ac.za"
          }
        }
      }
    }
  end

  defp callback_conn(assigns, session \\ %{}) do
    build_conn()
    |> Plug.Test.init_test_session(session)
    |> Plug.Conn.assign(:ueberauth_auth, assigns)
    |> GoogleAuthController.callback(%{})
  end

  test "verifies the email and signs in an admin", %{conn: _conn} do
    conn =
      callback_conn(
        auth("y.motara@ru.ac.za", true),
        %{redirect_after_login: "/records"}
      )

    assert redirected_to(conn) == "/records"
    assert get_session(conn, :role) == "admin"
    assert get_session(conn, :profile)[:email] == "y.motara@ru.ac.za"
    assert get_session(conn, :profile)[:email_verified] == true
    assert get_session(conn, :redirect_after_login) == nil
  end

  test "signs in a non-admin user", %{conn: _conn} do
    conn = callback_conn(auth("someone@example.com", true))

    assert redirected_to(conn) == "/"
    assert get_session(conn, :role) == "user"
  end

  test "rejects an unverified email", %{conn: _conn} do
    conn = callback_conn(auth("someone@example.com", false))

    assert json_response(conn, 401) == %{"error" => "Authentication failed"}
    assert get_session(conn, :profile) == nil
  end

  test "rejects a callback with no email", %{conn: _conn} do
    conn =
      %Ueberauth.Auth{uid: "subject", provider: :google, strategy: Ueberauth.Strategy.Oidcc}
      |> then(&callback_conn(&1))

    assert json_response(conn, 401) == %{"error" => "Authentication failed"}
    assert get_session(conn, :profile) == nil
  end

  test "returns an authentication failure for a failed callback", %{conn: conn} do
    conn =
      conn
      |> Plug.Test.init_test_session(%{})
      |> Plug.Conn.assign(:ueberauth_failure, %Ueberauth.Failure{provider: :google})
      |> GoogleAuthController.callback(%{})

    assert json_response(conn, 401) == %{"error" => "Authentication failed"}
  end
end
