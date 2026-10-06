defmodule JeopartyWeb.UserLive.LoginTest do
  use JeopartyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Jeoparty.AccountsFixtures

  describe "login page" do
    test "renders login page", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/users/log-in")

      assert html =~ "Get into the party"
      assert html =~ "Send me a magic link"
    end
  end

  describe "user login - magic link" do
    test "sends magic link email when user exists", %{conn: conn} do
      user = user_fixture()

      {:ok, lv, _html} = live(conn, ~p"/users/log-in")

      {:ok, _lv, html} =
        form(lv, "#login_form_magic", user: %{email: user.email})
        |> render_submit()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ "If your email is in our system"

      assert Jeoparty.Repo.get_by!(Jeoparty.Accounts.UserToken, user_id: user.id).context ==
               "login"
    end

    test "creates a passwordless account for a new email", %{conn: conn} do
      email = unique_user_email()
      {:ok, lv, _html} = live(conn, ~p"/users/log-in")

      {:ok, _lv, html} =
        form(lv, "#login_form_magic", user: %{email: email})
        |> render_submit()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ "If your email is in our system"
      assert user = Jeoparty.Accounts.get_user_by_email(email)

      assert Jeoparty.Repo.get_by!(Jeoparty.Accounts.UserToken, user_id: user.id).context ==
               "login"
    end
  end

  describe "re-authentication (sudo mode)" do
    setup %{conn: conn} do
      user = user_fixture()
      %{user: user, conn: log_in_user(conn, user)}
    end

    test "shows login page with email filled in", %{conn: conn, user: user} do
      {:ok, lv, html} = live(conn, ~p"/users/log-in")

      assert html =~ "You need to reauthenticate"
      refute html =~ "Register"
      assert html =~ "Send me a magic link"

      assert has_element?(lv, "#login_form_magic input[type=email]")
      assert html =~ user.email
    end
  end
end
