defmodule JeopartyWeb.UserLive.RegistrationTest do
  use JeopartyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Jeoparty.AccountsFixtures

  describe "registration compatibility route" do
    test "uses the consolidated magic-link form", %{conn: conn} do
      {:ok, lv, html} = live(conn, ~p"/users/register")

      assert html =~ "Get into the party"
      assert has_element?(lv, "#login_form_magic")
      refute html =~ "Register for an account"
    end

    test "creates a passwordless account through the shared form", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/users/register")
      email = unique_user_email()

      {:ok, _lv, html} =
        lv
        |> form("#login_form_magic", user: %{email: email})
        |> render_submit()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ "If your email is in our system"
      assert user = Jeoparty.Accounts.get_user_by_email(email)

      assert Jeoparty.Repo.get_by!(Jeoparty.Accounts.UserToken, user_id: user.id).context ==
               "login"
    end

    test "does not reveal whether an email already exists", %{conn: conn} do
      user = user_fixture()
      {:ok, lv, _html} = live(conn, ~p"/users/register")

      {:ok, _lv, html} =
        lv
        |> form("#login_form_magic", user: %{email: user.email})
        |> render_submit()
        |> follow_redirect(conn, ~p"/users/log-in")

      assert html =~ "If your email is in our system"
      refute html =~ "has already been taken"
    end
  end
end
