defmodule JeopartyWeb.UserLive.MailAdapterBannerTest do
  use JeopartyWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  setup do
    original_mailer = Application.fetch_env!(:jeoparty, Jeoparty.Mailer)
    original_key = System.get_env("RESEND_API_KEY")

    Application.put_env(:jeoparty, Jeoparty.Mailer, adapter: Swoosh.Adapters.Local)

    on_exit(fn ->
      Application.put_env(:jeoparty, Jeoparty.Mailer, original_mailer)

      if original_key do
        System.put_env("RESEND_API_KEY", original_key)
      else
        System.delete_env("RESEND_API_KEY")
      end
    end)

    :ok
  end

  test "shows mailbox banner without a Resend key", %{conn: conn} do
    System.delete_env("RESEND_API_KEY")
    {:ok, view, _html} = live(conn, ~p"/users/log-in")
    assert has_element?(view, "#local-mail-adapter-banner")
  end

  test "hides mailbox banner when a Resend key is present", %{conn: conn} do
    System.put_env("RESEND_API_KEY", "re_test")
    {:ok, view, _html} = live(conn, ~p"/users/log-in")
    refute has_element?(view, "#local-mail-adapter-banner")
  end
end
