defmodule FluffyWeb.GoogleAuthController do
  use FluffyWeb, :controller
  require Logger

  plug(Ueberauth)

  # Add actual admin emails here
  @admin_emails ["phelokazidube@gmail.com", "y.motara@ru.ac.za"]

  @doc """
  The Ueberauth plug redirects to Google when this action is reached
  successfully. This clause handles the failure case.
  """
  def request(%{assigns: %{ueberauth_failure: _failure}} = conn, _params) do
    conn
    |> put_status(:unauthorized)
    |> json(%{error: "Authentication could not be started"})
  end

  def request(conn, _params) do
    redirect(conn, to: "/")
  end

  def callback(%{assigns: %{ueberauth_auth: %Ueberauth.Auth{} = auth}} = conn, _params) do
    with {:ok, email} <- verified_email(auth) do
      profile = profile_from_auth(auth)
      role = if email in @admin_emails, do: "admin", else: "user"

      redirect_path = get_session(conn, :redirect_after_login) || "/"

      conn
      |> configure_session(renew: true)
      |> put_session(:profile, profile)
      |> put_session(:role, role)
      |> delete_session(:redirect_after_login)
      |> redirect(to: redirect_path)
    else
      {:error, reason} ->
        Logger.warning("Google OIDC callback rejected: #{inspect(reason)}")

        conn
        |> put_status(:unauthorized)
        |> json(%{error: "Authentication failed"})
    end
  end

  def callback(%{assigns: %{ueberauth_failure: failure}} = conn, _params) do
    Logger.warning("Google OIDC callback failed: #{inspect(failure)}")

    conn
    |> put_status(:unauthorized)
    |> json(%{error: "Authentication failed"})
  end

  def callback(conn, _params) do
    conn
    |> put_status(:unauthorized)
    |> json(%{error: "Authentication failed"})
  end

  def logout(conn, _params) do
    conn
    |> configure_session(drop: true)
    |> redirect(to: "/")
  end

  defp verified_email(%Ueberauth.Auth{info: %{email: email}} = auth) when is_binary(email) do
    case Map.get(claims(auth), "email_verified") do
      true -> {:ok, email}
      "true" -> {:ok, email}
      _ -> {:error, :email_not_verified}
    end
  end

  defp verified_email(_auth), do: {:error, :missing_email}

  defp profile_from_auth(%Ueberauth.Auth{} = auth) do
    info = auth.info
    claims = claims(auth)

    %{
      sub: auth.uid,
      email: info.email,
      email_verified: Map.get(claims, "email_verified") in [true, "true"],
      name: info.name,
      given_name: info.first_name,
      family_name: info.last_name,
      picture: info.image,
      locale: Map.get(claims, "locale"),
      hd: Map.get(claims, "hd")
    }
  end

  defp claims(%Ueberauth.Auth{extra: %{raw_info: %{claims: claims}}}) when is_map(claims),
    do: claims

  defp claims(_auth), do: %{}
end
