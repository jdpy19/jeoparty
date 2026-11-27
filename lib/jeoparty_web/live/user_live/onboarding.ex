defmodule JeopartyWeb.UserLive.Onboarding do
  use JeopartyWeb, :live_view

  alias Jeoparty.Accounts
  alias JeopartyWeb.{Avatar, UserAuth}

  @impl true
  def mount(params, _session, socket) do
    query = UserAuth.party_query(params)
    user = socket.assigns.current_scope.user

    if Accounts.User.onboarding_complete?(user) do
      {:ok, push_navigate(socket, to: UserAuth.after_setup_path(query))}
    else
      name = if user.username == "Player", do: "", else: user.username

      {:ok,
       assign(socket,
         step: 1,
         party_query: query,
         name: name,
         avatar: nil,
         collection: Avatar.collection_for(user.avatar),
         name_form: name_form(user, name),
         signature_form: to_form(%{"signature" => ""}, as: :setup)
       )}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope} hide_navbar={true}>
      <main id="account-setup" class="mx-auto max-w-lg space-y-6 px-4 py-6 sm:py-12">
        <header class="space-y-3">
          <p class="text-xs font-bold uppercase tracking-widest text-primary">
            Player setup · {@step} of 3
          </p>
          <div class="flex gap-2" aria-label={"Step #{@step} of 3"}>
            <div
              :for={step <- 1..3}
              class={[
                "h-1.5 flex-1 rounded-full",
                if(step <= @step, do: "bg-primary", else: "bg-base-300")
              ]}
            />
          </div>
        </header>
        <.name_step :if={@step == 1} form={@name_form} />
        <.avatar_step :if={@step == 2} avatar={@avatar} collection={@collection} />
        <.signature_step :if={@step == 3} name={@name} avatar={@avatar} form={@signature_form} />
      </main>
    </Layouts.app>
    """
  end

  attr :form, :any, required: true

  defp name_step(assigns) do
    ~H"""
    <section class="space-y-6">
      <div>
        <h1 class="text-3xl font-black tracking-tight">What’s your name?</h1>
        <p class="mt-2 text-base-content/65">This is the name other players will see.</p>
      </div>
      <.form for={@form} id="setup-name-form" phx-submit="save_name" class="space-y-5">
        <.input
          field={@form[:username]}
          type="text"
          label="Your name"
          placeholder="e.g. Alex"
          autocomplete="nickname"
          maxlength="24"
          required
          phx-mounted={JS.focus()}
        />
        <.button id="setup-name-next" class="btn btn-primary btn-lg w-full">Continue
        <.icon name="hero-arrow-right" class="size-5" /></.button>
      </.form>
    </section>
    """
  end

  attr :avatar, :string, required: true
  attr :collection, :string, required: true

  defp avatar_step(assigns) do
    ~H"""
    <section class="space-y-5">
      <div>
        <h1 class="text-3xl font-black tracking-tight">Choose your avatar</h1>
        <p class="mt-2 text-base-content/65">Pick the face you’ll bring to the party.</p>
      </div>
      <div class="flex flex-wrap gap-2" aria-label="Avatar collections">
        <button
          :for={{label, collection} <- Avatar.collection_options()}
          type="button"
          phx-click="select_collection"
          phx-value-collection={collection}
          aria-pressed={to_string(@collection == collection)}
          class={[
            "rounded-full border px-4 py-2 text-sm font-semibold transition",
            if(@collection == collection,
              do: "border-primary bg-primary/10 text-primary",
              else: "border-base-300 hover:border-primary/50"
            )
          ]}
        >{label}</button>
      </div>
      <div id="setup-avatar-options" class="grid grid-cols-3 gap-3 sm:grid-cols-4">
        <button
          :for={{label, key, path} <- Avatar.options(@collection)}
          id={"setup-avatar-#{key}"}
          type="button"
          phx-click="choose_avatar"
          phx-value-avatar={key}
          aria-pressed={to_string(@avatar == key)}
          class={[
            "relative rounded-2xl border-2 p-1.5 transition hover:scale-[1.03]",
            if(@avatar == key,
              do: "border-primary bg-primary/10",
              else: "border-base-300 hover:border-primary/50"
            )
          ]}
        >
          <img src={path} alt="" class="aspect-square w-full rounded-xl object-cover" />
          <span class="mt-1 block truncate text-center text-xs font-semibold">{label}</span>
          <.icon
            :if={@avatar == key}
            name="hero-check-circle-solid"
            class="absolute right-1 top-1 size-6 rounded-full bg-base-100 text-primary"
          />
        </button>
      </div>
      <div class="flex gap-3">
        <button id="setup-avatar-back" type="button" phx-click="back" class="btn btn-outline btn-lg">Back</button>
        <button
          id="setup-avatar-next"
          type="button"
          phx-click="next"
          disabled={is_nil(@avatar)}
          class="btn btn-primary btn-lg flex-1"
        >Continue <.icon name="hero-arrow-right" class="size-5" /></button>
      </div>
    </section>
    """
  end

  attr :name, :string, required: true
  attr :avatar, :string, required: true
  attr :form, :any, required: true

  defp signature_step(assigns) do
    ~H"""
    <section class="space-y-5">
      <div class="flex items-center gap-4">
        <img src={Avatar.path(@avatar)} alt="Your avatar" class="size-16 rounded-2xl object-cover" />
        <div>
          <h1 class="text-3xl font-black tracking-tight">Sign your name</h1>
          <p class="mt-1 text-base-content/65">Write {@name} with your finger, stylus, or mouse.</p>
        </div>
      </div>
      <.form for={@form} id="setup-signature-form" phx-submit="finish" class="space-y-5">
        <div id="setup-signature-pad" phx-hook="SignaturePad" phx-update="ignore" class="space-y-2">
          <canvas
            width="640"
            height="280"
            aria-label="Handwritten name pad"
            class="block w-full touch-none rounded-2xl border-2 border-dashed border-base-300 bg-white"
          ></canvas>
          <.input field={@form[:signature]} type="hidden" />
          <button id="setup-signature-clear" type="button" class="btn btn-ghost btn-sm"><.icon
            name="hero-arrow-path"
            class="size-4"
          /> Clear and rewrite</button>
        </div>
        <div class="flex gap-3">
          <button
            id="setup-signature-back"
            type="button"
            phx-click="back"
            class="btn btn-outline btn-lg"
          >Back</button>
          <.button
            id="setup-finish"
            class="btn btn-primary btn-lg flex-1"
            phx-disable-with="Saving…"
          >Finish setup <.icon name="hero-check" class="size-5" /></.button>
        </div>
      </.form>
    </section>
    """
  end

  @impl true
  def handle_event(
        "save_name",
        %{"user" => %{"username" => name}},
        %{assigns: %{step: 1}} = socket
      ) do
    name = String.trim(name)
    changeset = Accounts.change_user_profile(socket.assigns.current_scope.user, %{username: name})

    if changeset.valid? do
      {:noreply, assign(socket, step: 2, name: name, name_form: to_form(changeset))}
    else
      {:noreply, assign(socket, :name_form, to_form(changeset, action: :validate))}
    end
  end

  def handle_event(
        "select_collection",
        %{"collection" => collection},
        %{assigns: %{step: 2}} = socket
      ) do
    if collection in Enum.map(Avatar.collection_options(), &elem(&1, 1)) do
      {:noreply, assign(socket, :collection, collection)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("choose_avatar", %{"avatar" => avatar}, %{assigns: %{step: 2}} = socket) do
    if Enum.any?(Avatar.options(socket.assigns.collection), fn {_, key, _} -> key == avatar end) do
      {:noreply, assign(socket, :avatar, avatar)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("next", _, %{assigns: %{step: 2, avatar: avatar}} = socket)
      when not is_nil(avatar),
      do: {:noreply, assign(socket, :step, 3)}

  def handle_event("back", _, %{assigns: %{step: step}} = socket) when step > 1,
    do: {:noreply, assign(socket, :step, step - 1)}

  def handle_event(
        "finish",
        %{"setup" => %{"signature" => signature}},
        %{assigns: %{step: 3}} = socket
      ) do
    case Accounts.complete_onboarding(socket.assigns.current_scope, %{
           username: socket.assigns.name,
           avatar: socket.assigns.avatar,
           signature: signature
         }) do
      {:ok, _user} ->
        {:noreply,
         push_navigate(socket, to: UserAuth.after_setup_path(socket.assigns.party_query))}

      {:error, _changeset} ->
        {:noreply,
         put_flash(socket, :error, "Write your name on the pad before finishing setup.")}
    end
  end

  def handle_event(_, _, socket), do: {:noreply, socket}

  defp name_form(user, name), do: to_form(Accounts.change_user_profile(user, %{username: name}))
end
