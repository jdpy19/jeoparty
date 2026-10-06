defmodule JeopartyWeb.UserLive.SettingsTest do
  use JeopartyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Jeoparty.AccountsFixtures

  alias Jeoparty.Accounts

  describe "Settings page" do
    test "displays the magic-link email without an email change form", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, html} =
        conn
        |> log_in_user(user)
        |> live(~p"/users/settings")

      assert html =~ user.email
      assert has_element?(lv, "#profile_form")
      assert has_element?(lv, "#avatar-collection-form")
      assert has_element?(lv, "#avatar-options")
      refute has_element?(lv, "#email_form")
      refute html =~ "Send confirmation link"
    end

    test "switches between avatar collections", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, _html} =
        conn
        |> log_in_user(user)
        |> live(~p"/users/settings")

      assert has_element?(lv, "#avatar-lion_formal")
      refute has_element?(lv, "#avatar-strawberry_bear")

      lv
      |> form("#avatar-collection-form",
        avatar_collection: %{collection: "fruit_friends"}
      )
      |> render_change()

      assert has_element?(lv, "#avatar-strawberry_bear")
      assert has_element?(lv, "#avatar-plum_owl")
      refute has_element?(lv, "#avatar-lion_formal")

      lv
      |> form("#profile_form",
        user: %{
          username: user.username,
          avatar: "strawberry_bear",
          button_color: user.button_color
        }
      )
      |> render_submit()

      assert Accounts.get_user!(user.id).avatar == "strawberry_bear"
    end

    test "redirects if user is not logged in", %{conn: conn} do
      assert {:error, redirect} = live(conn, ~p"/users/settings")

      assert {:redirect, %{to: path, flash: flash}} = redirect
      assert path == ~p"/users/log-in"
      assert %{"error" => "You must log in to access this page."} = flash
    end
  end
end
