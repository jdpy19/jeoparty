defmodule JeopartyWeb.UserLive.Settings do
  use JeopartyWeb, :live_view

  alias Ecto.Changeset
  alias Jeoparty.Accounts
  alias Jeoparty.Accounts.Scope
  alias JeopartyWeb.Avatar

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="min-h-[calc(100vh-5rem)] bg-base-200/40 px-4 py-8 sm:px-6 sm:py-12 lg:px-8">
        <div class="mx-auto max-w-2xl">
          <div class="mb-6 sm:mb-8">
            <.link navigate={~p"/party"} class="text-sm font-semibold text-primary hover:underline">← Back to party room</.link>
            <div class="mt-6 sm:mt-8">
              <p class="text-xs font-bold uppercase tracking-[0.2em] text-primary">Your account</p>
              <h1 class="mt-2 text-3xl font-black tracking-tight sm:text-5xl">Account settings</h1>
              <p class="mt-3 max-w-lg text-sm leading-6 text-base-content/60 sm:text-base">
                Your email is used for magic-link sign-in. Customize the identity shown while you play.
              </p>
            </div>
          </div>

          <section class="card border border-base-300 bg-base-100 shadow-xl shadow-primary/5">
            <div class="card-body p-5 sm:p-8">
              <div class="mb-5 flex flex-col gap-1 sm:mb-6 sm:flex-row sm:items-end sm:justify-between">
                <div>
                  <h2 class="text-xl font-bold">Magic-link email</h2>
                  <p class="text-sm text-base-content/55">Current email: {@current_email}</p>
                </div>
                <span class="badge badge-success badge-outline w-fit">Passwordless</span>
              </div>

              <div class="divider my-2" />

              <div>
                <h2 class="text-xl font-bold">Player preferences</h2>
                <p class="mt-1 text-sm text-base-content/55">These appear on the game screen.</p>
              </div>
              <.form
                for={@avatar_collection_form}
                id="avatar-collection-form"
                phx-change="select_avatar_collection"
                class="mt-4 max-w-xs"
              >
                <.input
                  field={@avatar_collection_form[:collection]}
                  type="select"
                  label="Avatar collection"
                  options={Avatar.collection_options()}
                />
              </.form>
              <.form
                for={@profile_form}
                id="profile_form"
                phx-submit="update_profile"
                phx-change="validate_profile"
                class="mt-2 space-y-4"
              >
                <.input field={@profile_form[:username]} type="text" label="Username" required />
                <fieldset>
                  <legend class="label mb-2">Avatar</legend>
                  <div
                    id="avatar-options"
                    style="grid-template-columns: repeat(auto-fill, 75px)"
                    class="grid justify-between gap-2"
                  >
                    <%= for {label, key, path} <- Avatar.options(@avatar_collection) do %>
                      <label for={"avatar-#{key}"} class="inline-block cursor-pointer">
                        <input
                          id={"avatar-#{key}"}
                          type="radio"
                          name={@profile_form[:avatar].name}
                          value={key}
                          checked={@profile_form[:avatar].value == key}
                          class="peer sr-only"
                        />
                        <span
                          style="display: inline-grid; width: 75px; height: 75px"
                          class="relative place-items-center overflow-visible rounded-full border-2 border-base-300 bg-base-200/50 transition hover:border-primary/50 peer-checked:border-primary peer-checked:ring-4 peer-checked:ring-primary/30"
                        >
                          <img
                            src={path}
                            alt={label}
                            width="75"
                            height="75"
                            class="rounded-full object-cover"
                          />
                          <span class="absolute -right-1 -top-1 grid size-4 place-items-center rounded-full bg-primary text-primary-content opacity-0 transition peer-checked:opacity-100">
                            <.icon name="hero-check" class="size-3" />
                          </span>
                        </span>
                        <span class="sr-only">{label}</span>
                      </label>
                    <% end %>
                  </div>
                </fieldset>
                <.input
                  field={@profile_form[:button_color]}
                  type="select"
                  label="Button color"
                  options={[
                    {"Red", "red"},
                    {"Blue", "blue"},
                    {"Green", "green"},
                    {"Purple", "purple"},
                    {"Orange", "orange"}
                  ]}
                />
                <div class="flex justify-end">
                  <.button variant="primary" phx-disable-with="Saving..." class="w-full sm:w-auto">Save player preferences</.button>
                </div>
              </.form>
            </div>
          </section>

          <div class="mt-4 rounded-xl border border-primary/20 bg-primary/5 p-4 text-sm leading-6 text-base-content/65 sm:mt-6 sm:p-5">
            Authentication is passwordless. Request a fresh magic link any time you need to sign in.
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    user = socket.assigns.current_scope.user
    profile_changeset = Accounts.change_user_profile(user)

    socket =
      socket
      |> assign(:current_email, user.email)
      |> assign(:avatar_collection, Avatar.collection_for(user.avatar))
      |> assign(
        :avatar_collection_form,
        avatar_collection_form(Avatar.collection_for(user.avatar))
      )
      |> assign(:profile_form, to_form(profile_changeset))

    {:ok, socket}
  end

  @impl true
  def handle_event(
        "select_avatar_collection",
        %{"avatar_collection" => %{"collection" => collection}},
        socket
      ) do
    collection =
      if collection in Enum.map(Avatar.collection_options(), &elem(&1, 1)),
        do: collection,
        else: socket.assigns.avatar_collection

    {:noreply,
     socket
     |> assign(:avatar_collection, collection)
     |> assign(:avatar_collection_form, avatar_collection_form(collection))}
  end

  def handle_event("validate_profile", %{"user" => attrs}, socket) do
    profile_form =
      socket.assigns.current_scope.user
      |> Accounts.change_user_profile(attrs)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, :profile_form, profile_form)}
  end

  def handle_event("update_profile", %{"user" => attrs}, socket) do
    case Accounts.update_user_profile(socket.assigns.current_scope.user, attrs) do
      {:ok, user} ->
        avatar_collection = Avatar.collection_for(user.avatar)

        {:noreply,
         socket
         |> assign(:current_scope, Scope.for_user(user))
         |> assign(:avatar_collection, avatar_collection)
         |> assign(:avatar_collection_form, avatar_collection_form(avatar_collection))
         |> assign(:profile_form, to_form(Accounts.change_user_profile(user)))
         |> put_flash(:info, "Player preferences saved.")}

      {:error, %Changeset{} = changeset} ->
        {:noreply, assign(socket, :profile_form, to_form(changeset, action: :insert))}
    end
  end

  defp avatar_collection_form(collection),
    do: to_form(%{"collection" => collection}, as: :avatar_collection)
end
