defmodule JeopartyWeb.UserLive.OnboardingTest do
  use JeopartyWeb.ConnCase, async: true

  import Phoenix.LiveViewTest
  import Jeoparty.AccountsFixtures

  alias Jeoparty.Accounts
  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Parties

  test "completes three steps and automatically joins the invited party", %{conn: conn} do
    host = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Game night"})
    user = unconfirmed_user_fixture()
    {token, _} = generate_user_magic_link_token(user)
    query = %{party_code: party.code}

    conn =
      post(conn, ~p"/users/log-in", %{"user" => %{"token" => token, "party_code" => party.code}})

    assert redirected_to(conn) == ~p"/users/setup?#{query}"
    {:ok, view, _html} = live(conn, ~p"/users/setup?#{query}")
    assert has_element?(view, "#setup-name-form")
    refute has_element?(view, "#app-navbar")
    view |> form("#setup-name-form", user: %{username: "A"}) |> render_submit()
    assert has_element?(view, "#setup-name-form")
    view |> form("#setup-name-form", user: %{username: "Alex"}) |> render_submit()
    assert has_element?(view, "#setup-avatar-next[disabled]")
    refute has_element?(view, "#app-navbar")
    view |> element("#setup-avatar-fox_formal") |> render_click()
    assert has_element?(view, "#setup-avatar-fox_formal[aria-pressed=true]")
    view |> element("#setup-avatar-back") |> render_click()
    assert has_element?(view, "#setup-name-form input[value=Alex]")
    view |> form("#setup-name-form", user: %{username: "Alex"}) |> render_submit()
    view |> element("#setup-avatar-next") |> render_click()
    assert has_element?(view, "#setup-signature-pad canvas")
    refute has_element?(view, "#app-navbar")
    view |> form("#setup-signature-form", setup: %{signature: ""}) |> render_submit()
    assert has_element?(view, "#setup-signature-form")
    refute Accounts.get_user!(user.id).onboarded_at

    view
    |> form("#setup-signature-form")
    |> render_submit(setup: %{signature: signature_fixture()})

    join_path = ~p"/party/#{party.code}/join?#{query}"
    assert_redirect(view, join_path)
    saved = Accounts.get_user!(user.id)
    assert saved.username == "Alex"
    assert saved.avatar == "fox_formal"
    assert saved.signature == signature_fixture()
    assert saved.onboarded_at
    assert {:error, {:live_redirect, %{to: "/"}}} = live(conn, ~p"/users/setup")
    assert {:ok, join_view, _} = live(conn, join_path)
    assert_redirect(join_view, ~p"/party/#{party.code}/game")
    assert Parties.member_for_user(Parties.get_party_by_code(party.code), user.id)
  end

  test "an incomplete account is sent to setup rather than the normal home page", %{conn: conn} do
    user = unconfirmed_user_fixture()
    {token, _} = generate_user_magic_link_token(user)
    conn = post(conn, ~p"/users/log-in", %{"user" => %{"token" => token}})
    assert redirected_to(conn) == ~p"/users/setup"
    assert {:error, {:redirect, %{to: "/users/setup"}}} = live(conn, ~p"/")
  end

  test "returning players skip onboarding and automatically join", %{conn: conn} do
    host = user_fixture()
    user = user_fixture()
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Game night"})
    {token, _} = generate_user_magic_link_token(user)
    query = %{party_code: party.code}

    conn =
      post(conn, ~p"/users/log-in", %{"user" => %{"token" => token, "party_code" => party.code}})

    join_path = ~p"/party/#{party.code}/join?#{query}"
    assert redirected_to(conn) == join_path
    assert {:ok, view, _} = live(conn, join_path)
    assert_redirect(view, ~p"/party/#{party.code}/game")
  end

  test "previously grandfathered accounts must choose an avatar and sign before joining", %{
    conn: conn
  } do
    host = user_fixture()

    user =
      user_fixture()
      |> Ecto.Changeset.change(username: "Legacy Player", signature: nil)
      |> Jeoparty.Repo.update!()

    assert user.onboarded_at
    refute Accounts.User.onboarding_complete?(user)
    {:ok, party} = Parties.create_party(Scope.for_user(host), %{"name" => "Game night"})
    query = %{party_code: party.code}
    join_path = ~p"/party/#{party.code}/join?#{query}"
    setup_path = ~p"/users/setup?#{query}"

    assert {:error, {:redirect, %{to: ^setup_path}}} = live(log_in_user(conn, user), join_path)

    {token, _} = generate_user_magic_link_token(user)

    conn =
      post(conn, ~p"/users/log-in", %{"user" => %{"token" => token, "party_code" => party.code}})

    assert redirected_to(conn) == setup_path
    {:ok, view, _} = live(conn, setup_path)
    assert has_element?(view, "#setup-name-form input[value='Legacy Player']")
    view |> form("#setup-name-form") |> render_submit()
    assert has_element?(view, "#setup-avatar-options")
    view |> element("#setup-avatar-owl_formal") |> render_click()
    view |> element("#setup-avatar-next") |> render_click()
    assert has_element?(view, "#setup-signature-pad canvas")

    view
    |> form("#setup-signature-form")
    |> render_submit(setup: %{signature: signature_fixture()})

    assert_redirect(view, join_path)
    assert Accounts.User.onboarding_complete?(Accounts.get_user!(user.id))
    assert {:ok, join_view, _} = live(conn, join_path)
    assert_redirect(join_view, ~p"/party/#{party.code}/game")
  end

  test "logged out QR visitors retain the query through confirmation", %{conn: conn} do
    user = unconfirmed_user_fixture()
    {token, _} = generate_user_magic_link_token(user)
    query = %{party_code: "ABCD1234"}

    assert redirected_to(get(conn, ~p"/party/ABCD1234/join?#{query}")) ==
             ~p"/users/log-in?#{query}"

    {:ok, view, _} = live(conn, ~p"/users/log-in/#{token}?#{query}")
    assert has_element?(view, "#confirmation_form input[name='user[party_code]'][value=ABCD1234]")
    confirmation = form(view, "#confirmation_form")
    render_submit(confirmation)
    result = follow_trigger_action(confirmation, conn)
    assert redirected_to(result) == ~p"/users/setup?#{query}"
  end

  test "invalid party code returns a returning player to the party list", %{conn: conn} do
    query = %{party_code: "NOTFOUND"}
    conn = log_in_user(conn, user_fixture())

    assert {:error, {:live_redirect, %{to: "/party", flash: %{"error" => _}}}} =
             live(conn, ~p"/party/NOTFOUND/join?#{query}")
  end

  test "login emails carry the party query", %{conn: conn} do
    email = unique_user_email()
    query = %{party_code: "ABCD1234"}
    {:ok, view, _} = live(conn, ~p"/users/log-in?#{query}")
    view |> form("#login_form_magic", user: %{email: email}) |> render_submit()
    assert_redirect(view, ~p"/users/log-in?#{query}")
    assert_receive {:email, message}
    assert message.text_body =~ "?party_code=ABCD1234"
  end
end
