defmodule FluffyWeb.Layouts do
  @moduledoc """
  This module holds different layouts used by your application.

  See the `layouts` directory for all templates available.
  The "root" layout is a skeleton rendered as part of the
  application router. The "app" layout is set as the default
  layout on both `use FluffyWeb, :controller` and
  `use FluffyWeb, :live_view`.
  """
  use FluffyWeb, :html

  embed_templates("layouts/*")

  @doc """
  Returns the navigation link classes, including an active state when the
  current path matches the link target or a nested page under it.
  """
  def nav_link_class(current_path, target) when is_binary(current_path) do
    if current_path == target or
         (target != "/home" and String.starts_with?(current_path, target <> "/")) do
      "nav-link nav-link-active"
    else
      "nav-link"
    end
  end

  def nav_link_class(_current_path, _target), do: "nav-link"
end
