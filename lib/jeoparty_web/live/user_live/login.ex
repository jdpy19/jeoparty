defmodule JeopartyWeb.UserLive.Login do
  use JeopartyWeb, :live_view

  alias Jeoparty.Accounts
  alias JeopartyWeb.UserAuth

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-sm space-y-4">
        <div class="text-center">
          <.header>
            <p>Get into the party</p>
            <:subtitle>
              <%= if @current_scope do %>
                You need to reauthenticate to perform sensitive actions on your account.
              <% else %>
                <span class="text-base-content/65">
                  Enter your email and we’ll send you a secure magic link. New players are signed
                  up automatically.
                </span>
              <% end %>
            </:subtitle>
          </.header>
        </div>

        <div :if={local_mail_adapter?()} id="local-mail-adapter-banner" class="alert alert-info">
          <.icon name="hero-information-circle" class="size-6 shrink-0" />
          <div>
            <p>You are running the local mail adapter.</p>
            <p>
              To see sent emails, visit <.link href="/dev/mailbox" class="underline">the mailbox page</.link>.
            </p>
          </div>
        </div>

        <.form
          for={@form}
          id="login_form_magic"
          action={~p"/users/log-in"}
          phx-submit="submit_magic"
        >
          <.input
            readonly={!!@current_scope}
            field={@form[:email]}
            type="email"
            label="Email"
            autocomplete="username"
            spellcheck="false"
            required
            phx-mounted={JS.focus()}
          />
          <.button phx-disable-with="Sending link..." class="btn btn-primary w-full">
            Send me a magic link <span aria-hidden="true">→</span>
          </.button>
        </.form>

        <div class="rounded-xl border border-primary/20 bg-primary/5 p-4 text-center text-sm text-base-content/65">
          No password to remember. Jeoparty uses a secure one-time link sent to your email.
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(params, _session, socket) do
    email =
      Phoenix.Flash.get(socket.assigns.flash, :email) ||
        get_in(socket.assigns, [:current_scope, Access.key(:user), Access.key(:email)])

    form = to_form(%{"email" => email}, as: "user")

    {:ok,
     assign(socket, form: form, trigger_submit: false, party_query: UserAuth.party_query(params))}
  end

  @impl true
  def handle_event("submit_magic", %{"user" => %{"email" => email}}, socket) do
    query = socket.assigns.party_query

    case Accounts.get_or_register_user(email) do
      {:ok, user} ->
        Accounts.deliver_login_instructions(
          user,
          fn token ->
            public_url(
              ~p"/users/log-in/#{token}?#{query}",
              url(~p"/users/log-in/#{token}?#{query}")
            )
          end
        )

      {:error, _changeset} ->
        :ok
    end

    info =
      "If your email is in our system, you will receive instructions for logging in shortly."

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> push_navigate(to: ~p"/users/log-in?#{query}")}
  end

  defp local_mail_adapter? do
    System.get_env("RESEND_API_KEY") in [nil, ""] and
      Application.get_env(:jeoparty, Jeoparty.Mailer)[:adapter] == Swoosh.Adapters.Local
  end
end
