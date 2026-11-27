defmodule JeopartyWeb.PartyLive.GameComponents do
  @moduledoc "Stateless UI components shared by the party game screen."

  use JeopartyWeb, :html

  alias Jeoparty.Parties
  alias JeopartyWeb.Avatar

  attr :current_member, :any, default: nil
  attr :user, :any, required: true
  attr :party, :any, required: true
  attr :current_rank, :any, default: nil
  attr :match_wins, :integer, default: 0
  attr :identity_editable, :boolean, default: false

  def player_header(assigns) do
    ~H"""
    <div
      id="player-screen-header"
      class="player-toolbar relative z-10 flex w-full shrink-0 items-center gap-2 px-3 py-2"
    >
      <.link
        id="exit-game-button"
        navigate={~p"/"}
        class="grid size-9 shrink-0 place-items-center rounded-lg border border-base-content/10 bg-base-100/85 shadow-md backdrop-blur transition hover:-translate-x-0.5 hover:bg-base-100"
        aria-label="Exit game"
      >
        <.icon name="hero-arrow-left" class="size-4" />
      </.link>

      <div id="player-header-profile" class="flex min-w-0 flex-1 justify-center">
        <button
          :if={@current_member && @identity_editable}
          id="player-identity"
          type="button"
          phx-click="toggle_identity"
          class="flex max-w-full items-center gap-2 rounded-full px-2 py-1 transition hover:bg-base-100/70 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          aria-label="Change your player name or avatar"
        >
          <img
            src={Avatar.path(@user.avatar)}
            alt="Your avatar"
            class="size-9 shrink-0 rounded-full bg-base-100 object-cover shadow-sm"
          />
          <span class="truncate text-sm font-bold">{@current_member.username}</span>
          <.icon name="hero-pencil-square" class="size-4 shrink-0 text-base-content/45" />
        </button>
        <div
          :if={@current_member && not @identity_editable}
          id="player-identity"
          class="flex max-w-full items-center gap-2 px-2 py-1"
        >
          <img
            src={Avatar.path(@user.avatar)}
            alt="Your avatar"
            class="size-9 shrink-0 rounded-full bg-base-100 object-cover shadow-sm"
          />
          <span class="truncate text-sm font-bold">{@current_member.username}</span>
        </div>
      </div>

      <div id="player-header-actions" class="shrink-0">
        <div
          :if={@current_member}
          id="player-scoreboard"
          class="text-right text-[0.65rem] font-bold uppercase tracking-wider"
        >
          <p class="text-base-content/60">
            Position <strong class="font-mono text-base-content">#{@current_rank}</strong>
          </p>
          <p class="text-base-content/60">
            Score <strong class="font-mono text-warning">{@current_member.score}</strong>
          </p>
          <p :if={@party.game_mode == "recently_knighted"} class="text-base-content/60">
            Match wins <strong class="font-mono text-warning">{@match_wins}</strong>
          </p>
        </div>
      </div>
    </div>
    """
  end

  attr :party, :any, required: true
  attr :remote_mode_available, :boolean, default: false

  def host_header(assigns) do
    ~H"""
    <div
      id="host-screen-header"
      class="mb-8 flex flex-col gap-4 sm:flex-row sm:items-start sm:justify-between"
    >
      <div>
        <.link
          navigate={~p"/party/#{@party.code}"}
          class="text-sm font-semibold text-primary hover:underline"
        >
          ← Back to manage room
        </.link>
        <p class="mt-6 text-xs font-bold uppercase tracking-[0.2em] text-primary">
          Now playing
        </p>
        <h1 class="mt-2 text-4xl font-black tracking-tight sm:text-6xl">
          {Parties.game_mode_label(@party.game_mode)}
        </h1>
        <p class="mt-3 text-base-content/60">
          {@party.name} · Round {display_round_number(@party)}
        </p>
      </div>
      <div class="flex items-center gap-2">
        <button
          :if={@remote_mode_available}
          id="toggle-host-mobile-mode"
          type="button"
          phx-click="toggle_host_mobile_mode"
          class="host-remote-mode-button btn btn-sm shadow-sm"
        >
          Remote mode
        </button>
      </div>
    </div>
    """
  end

  attr :party, :any, required: true
  attr :first_click, :any, default: nil
  attr :latest_round, :any, required: true
  attr :go_timer, :any, default: nil
  attr :display_only, :boolean, default: false

  def round_status(assigns) do
    ~H"""
    <%= cond do %>
      <% @party.game_armed -> %>
        <div
          id="game-holding"
          class="mb-8 rounded-2xl border-2 border-warning/40 bg-warning/15 p-6 text-center shadow-xl shadow-warning/10 sm:p-10"
        >
          <p class={[
            "font-black uppercase tracking-[0.3em] text-warning",
            if(@display_only, do: "text-4xl sm:text-6xl", else: "text-xs")
          ]}>
            {if @display_only && delayed_start?(@party) && @party.started_at,
              do: "Get ready, get set....",
              else: "Everyone ready?"}
          </p>
          <h2 class="mt-3 text-4xl font-black tracking-tight sm:text-6xl">
            {Parties.game_mode_label(@party.game_mode)}
          </h2>
          <p :if={@display_only} class="mt-4 text-xl font-semibold text-base-content/70">
            Waiting for the host to start…
          </p>
          <%= if not @display_only && delayed_start?(@party) do %>
            <p class="mt-3 text-base-content/60">
              Press the button and the round will begin after a random delay.
              Player buttons appear during the countdown; early clicks are penalized.
            </p>
            <button
              id="host-delayed-go-button"
              type="button"
              phx-click="go_game"
              disabled={@go_timer != nil || not is_nil(@party.started_at)}
              class="btn btn-warning btn-lg mt-6 min-w-48 text-xl font-black"
            >
              Get ready, get set...
            </button>
          <% end %>
          <%= if not @display_only && not delayed_start?(@party) do %>
            <p class="mt-3 text-base-content/60">Players are in position. Start when you’re ready.</p>
            <button
              id="host-deadman-go-button"
              type="button"
              phx-click="go_game"
              class="btn btn-warning btn-lg mt-6 min-w-48 text-xl font-black"
            >
              Get ready, get set...
            </button>
          <% end %>
        </div>
      <% fast_finger_signal?(@party, @first_click) -> %>
        <div
          id="fast-finger-go-signal"
          class="mb-8 grid min-h-72 place-items-center rounded-3xl border-4 border-success-content/20 bg-success p-8 text-center text-success-content shadow-2xl shadow-success/30 sm:min-h-96"
        >
          <div>
            <p class="text-sm font-black uppercase tracking-[0.4em] opacity-70">Round started</p>
            <h2 class="mt-3 text-7xl font-black tracking-tight sm:text-9xl">GO!</h2>
          </div>
        </div>
      <% @first_click && @party.game_mode == "fastest_finger" -> %>
        <div
          id="game-winner"
          class="mb-8 rounded-2xl border-2 border-warning/40 bg-warning/15 p-6 text-center shadow-xl shadow-warning/10 sm:p-10"
        >
          <p class="text-xs font-black uppercase tracking-[0.3em] text-warning">Winner</p>
          <img
            src={Avatar.path(@first_click.avatar)}
            alt={"#{@first_click.username}'s avatar"}
            class="game-winner-avatar mx-auto mt-4 rounded-full border-4 border-warning/30 bg-warning/10 object-cover shadow-lg"
          />
          <h2 class="mt-3 text-4xl font-black tracking-tight sm:text-6xl">
            {@first_click.username}
          </h2>
          <p class="mt-3 text-sm text-base-content/60">
            Reacted in {format_reaction_ms(@first_click.reaction_ms)}
            <span :if={@first_click.false_start}>
              (includes {format_penalty_ms(@first_click.penalty_ms)} penalty)
            </span>
          </p>
        </div>
      <% click_race_winner?(@party, @latest_round) -> %>
        <div
          id="game-winner"
          class="mb-8 rounded-2xl border-2 border-warning/40 bg-warning/15 p-6 text-center shadow-xl shadow-warning/10 sm:p-10"
        >
          <p class="text-xs font-black uppercase tracking-[0.3em] text-warning">Winner</p>
          <img
            :if={@latest_round.winner_avatar}
            src={Avatar.path(@latest_round.winner_avatar)}
            alt={"#{@latest_round.winner_username}'s avatar"}
            class="game-winner-avatar mx-auto mt-4 rounded-full border-4 border-white bg-white object-cover shadow-lg"
          />
          <h2 class="mt-3 text-4xl font-black tracking-tight sm:text-6xl">
            {@latest_round.winner_username}
          </h2>
          <p class="mt-3 text-sm text-base-content/60">
            Reached the target with {@latest_round.winner_clicks} clicks.
          </p>
        </div>
      <% not @party.game_started -> %>
        <div
          id="game-ready"
          class="mb-8 rounded-2xl border border-primary/30 bg-primary/10 p-6 text-center sm:p-10"
        >
          <p class="text-xs font-black uppercase tracking-[0.3em] text-primary">
            {Parties.game_mode_label(@party.game_mode)} · Round {@party.round_number}
          </p>
          <h2 class="mt-3 text-3xl font-black tracking-tight sm:text-5xl">
            {Parties.game_mode_description(@party.game_mode)}
          </h2>
          <p class="mt-3 text-base-content/60">The host can start another round anytime.</p>
        </div>
      <% true -> %>
    <% end %>
    """
  end

  attr :results, :any, required: true
  attr :final, :boolean, default: false

  def fastest_finger_results_panel(assigns) do
    assigns = assign(assigns, :status, fastest_finger_status(assigns.final))

    ~H"""
    <div
      id="fastest-finger-results"
      data-state={@status.state}
      class="mb-8 overflow-hidden rounded-2xl border border-base-content/10 bg-base-100 shadow-xl"
    >
      <div class="flex items-center justify-between gap-3 border-b border-base-content/10 px-5 py-4 sm:px-6">
        <div>
          <h2 class="font-black tracking-tight">
            {@status.title}
          </h2>
          <p class="text-xs text-base-content/55">Fastest valid reaction wins.</p>
        </div>
        <span class="inline-flex items-center gap-2 text-xs font-bold uppercase tracking-[0.18em] text-success">
          <span class="size-2 rounded-full bg-success"></span>
          {@status.label}
        </span>
      </div>
      <div id="fastest-finger-result-list" phx-update="stream">
        <div
          id="fastest-finger-results-empty"
          class="hidden only:block px-5 py-8 text-center text-sm text-base-content/50"
        >
          Waiting for the first player…
        </div>
        <.fastest_finger_result
          :for={{id, result} <- @results}
          id={id}
          result={result}
        />
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :result, :map, required: true

  defp fastest_finger_result(assigns) do
    ~H"""
    <div
      id={@id}
      class="flex items-center gap-3 border-b border-base-content/10 px-5 py-3 last:border-b-0 sm:px-6"
    >
      <span class="grid size-8 place-items-center rounded-full bg-primary/10 font-mono text-sm font-black text-primary">
        {@result.rank}
      </span>
      <img
        src={Avatar.path(@result.avatar)}
        alt={"#{@result.username}'s avatar"}
        class="size-8 rounded-full bg-primary/10 object-cover"
      />
      <div class="min-w-0 flex-1">
        <p class="truncate font-bold">{@result.username}</p>
        <p class="mt-0.5 text-xs text-base-content/50">
          <%= if @result.false_start do %>
            <span class="text-error">False start</span>
            <span class="ml-1 rounded-full bg-error/10 px-1.5 py-0.5 text-[0.65rem] font-bold text-error">
              +{format_penalty_ms(@result.penalty_ms)}
            </span>
          <% else %>
            Reaction recorded
          <% end %>
        </p>
      </div>
      <div class="shrink-0 text-right">
        <%= if @result.clicked_at do %>
          <p class="font-mono text-sm font-black tabular-nums">
            {format_reaction_ms(@result.reaction_ms)}
          </p>
          <p class="mt-0.5 text-[0.65rem] text-base-content/50">
            {format_click_time(@result.clicked_at)}
          </p>
        <% else %>
          <span class="rounded-full bg-base-200 px-2 py-1 text-xs font-bold text-base-content/55">
            No valid click
          </span>
        <% end %>
      </div>
    </div>
    """
  end

  defp fastest_finger_status(true),
    do: %{state: "final", title: "Final results", label: "Complete"}

  defp fastest_finger_status(false),
    do: %{state: "live", title: "Live results", label: "Live"}

  attr :party, :any, required: true
  attr :results, :any, required: true
  attr :final, :boolean, default: false

  def click_race_results_panel(assigns) do
    ~H"""
    <div
      id="click-race-results"
      data-state={if(@final, do: "final", else: "live")}
      class="mb-8 overflow-hidden rounded-3xl border border-base-content/10 bg-base-100 shadow-xl"
    >
      <div class="flex items-center justify-between gap-4 border-b border-base-content/10 px-5 py-4 sm:px-6">
        <div>
          <p class="text-xs font-black uppercase tracking-[0.22em] text-primary">
            Round {@party.round_number}
          </p>
          <h2 class="mt-1 text-xl font-black tracking-tight sm:text-2xl">
            {if @final, do: "Final results", else: "Click race"}
          </h2>
        </div>
        <div class="text-right">
          <p class="font-mono text-2xl font-black text-primary">{@party.click_race_target}</p>
          <p class="text-[0.65rem] font-bold uppercase tracking-[0.18em] text-base-content/45">
            clicks to win
          </p>
        </div>
      </div>
      <div id="click-race-result-list" phx-update="stream" class="divide-y divide-base-content/10">
        <div
          id="click-race-results-empty"
          class="hidden only:block px-5 py-8 text-center text-sm text-base-content/50"
        >
          Waiting for players…
        </div>
        <div
          :for={{id, result} <- @results}
          id={id}
          data-rank={result.rank}
          data-clicks={result.clicks}
          data-button-color={result.button_color}
          class="px-4 py-3 sm:px-6"
        >
          <div class="flex items-center justify-between gap-3">
            <div class="flex min-w-0 items-center gap-3">
              <span class="grid size-7 shrink-0 place-items-center rounded-full bg-base-200 font-mono text-xs font-black text-base-content/60">
                {result.rank}
              </span>
              <img
                src={Avatar.path(result.avatar)}
                alt={"#{result.username}'s avatar"}
                class="size-8 shrink-0 rounded-full bg-primary/10 object-cover"
              />
              <span class="truncate font-bold">{result.username}</span>
            </div>
            <span class="shrink-0 font-mono text-sm font-black">
              {result.clicks}<span class="text-base-content/35">/{@party.click_race_target}</span>
            </span>
          </div>
          <p
            :if={result.finished}
            id={"#{id}-placement"}
            class="mt-2 rounded-lg bg-warning/15 px-3 py-2 text-sm font-black text-warning"
          >
            {JeopartyWeb.PartyLive.GameResults.placement(result.rank)}
          </p>
          <div
            class="relative mt-3 h-10"
            role="progressbar"
            aria-label={"#{result.username} progress"}
            aria-valuemin="0"
            aria-valuemax={@party.click_race_target}
            aria-valuenow={max(result.clicks, 0)}
          >
            <div class="absolute inset-x-5 top-1/2 h-2 -translate-y-1/2 overflow-hidden rounded-full bg-base-300">
              <div
                id={"#{id}-progress-fill"}
                class={[
                  "h-full rounded-full transition-[width] duration-200 ease-out",
                  race_progress_class(result.button_color)
                ]}
                style={"width: #{race_progress_percent(result.clicks, @party.click_race_target)}%"}
              >
              </div>
            </div>
            <div
              class="absolute top-1/2 size-10 -translate-x-1/2 -translate-y-1/2 transition-[left] duration-200 ease-out"
              style={"left: #{race_avatar_position(result.clicks, @party.click_race_target)}%"}
            >
              <img
                src={Avatar.path(result.avatar)}
                alt={"#{result.username}'s avatar"}
                class={[
                  "size-10 rounded-full border-2 border-white bg-white object-cover shadow-md ring-4",
                  race_avatar_ring_class(result.button_color)
                ]}
              />
            </div>
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :avatar_collection_form, :any, required: true
  attr :profile_form, :any, required: true
  attr :avatar_options, :list, required: true

  def identity_editor(assigns) do
    ~H"""
    <div
      id="player-identity-editor"
      class="mb-3 w-full rounded-2xl border border-base-content/10 bg-base-100 p-3 shadow-xl"
    >
      <div class="flex items-center justify-between gap-3">
        <p class="text-sm font-black">Player setup</p>
        <button
          id="close-player-identity"
          type="button"
          phx-click="toggle_identity"
          class="btn btn-ghost btn-xs"
          aria-label="Close player setup"
        >
          <.icon name="hero-x-mark" class="size-4" />
        </button>
      </div>
      <.form
        for={@avatar_collection_form}
        id="avatar-collection-form"
        phx-change="select_avatar_collection"
        class="mt-2"
      >
        <.input
          field={@avatar_collection_form[:collection]}
          type="select"
          label="Avatar collection"
          options={Avatar.collection_options()}
          class="h-9 w-full rounded-lg border border-base-content/15 bg-base-100 px-3 text-sm"
        />
      </.form>
      <.form
        for={@profile_form}
        id="player-profile-form"
        phx-submit="save_identity"
        class="mt-2 grid grid-cols-1 gap-2"
      >
        <.input
          field={@profile_form[:username]}
          type="text"
          label="Name"
          maxlength="24"
          class="h-10 w-full rounded-lg border border-base-content/15 bg-base-100 px-3 text-sm"
        />
        <.input
          field={@profile_form[:avatar]}
          type="select"
          label="Avatar"
          options={@avatar_options}
          class="h-10 w-full rounded-lg border border-base-content/15 bg-base-100 px-3 text-sm"
        />
        <.input
          field={@profile_form[:button_color]}
          type="select"
          label="Button color"
          options={button_color_options()}
          class="h-10 w-full rounded-lg border border-base-content/15 bg-base-100 px-3 text-sm"
        />
        <.button
          id="save-player-identity"
          class="btn btn-primary btn-sm mt-1 h-10 w-full"
        >Save</.button>
      </.form>
    </div>
    """
  end

  defp button_color_options do
    [
      {"Red", "red"},
      {"Blue", "blue"},
      {"Green", "green"},
      {"Purple", "purple"},
      {"Orange", "orange"}
    ]
  end

  attr :party, :any, required: true
  attr :go_timer, :any, default: nil
  attr :gamepad_inputs, :any, required: true
  attr :battle_state, :map, default: %{}
  attr :show_dragon_control, :boolean, default: true
  attr :show_end_round, :boolean, default: true
  attr :rest, :global, default: %{}

  def host_controls(assigns) do
    ~H"""
    <div
      id="host-game-view"
      class="w-full rounded-xl border border-warning/30 bg-warning/10 p-6 text-center"
      {@rest}
    >
      <.host_round_controls
        party={@party}
        go_timer={@go_timer}
        battle_state={@battle_state}
        show_dragon_control={@show_dragon_control}
        show_end_round={@show_end_round}
      />
      <.host_restart_control party={@party} />
      <.test_input_monitor party={@party} gamepad_inputs={@gamepad_inputs} />
    </div>
    """
  end

  attr :party, :any, required: true
  attr :go_timer, :any, default: nil
  attr :battle_state, :map, required: true
  attr :show_dragon_control, :boolean, required: true
  attr :show_end_round, :boolean, required: true

  defp host_round_controls(assigns) do
    ~H"""
    <div id="host-game-controls" class="mt-5 flex flex-wrap items-center justify-center gap-2">
      <.host_start_control party={@party} go_timer={@go_timer} />
      <.host_round_actions
        party={@party}
        battle_state={@battle_state}
        show_dragon_control={@show_dragon_control}
        show_end_round={@show_end_round}
      />
    </div>
    """
  end

  attr :party, :any, required: true
  attr :go_timer, :any, default: nil

  defp host_start_control(assigns) do
    ~H"""
    <button
      :if={@party.game_armed && delayed_start?(@party)}
      id="host-delayed-go-control"
      type="button"
      phx-click="go_game"
      disabled={@go_timer != nil || not is_nil(@party.started_at)}
      class="btn btn-warning btn-lg min-w-48 font-black"
    >
      Get ready, get set...
    </button>
    <button
      :if={@party.game_armed && not delayed_start?(@party)}
      id="host-go-button"
      type="button"
      class="btn btn-warning btn-lg min-w-48"
      phx-click="go_game"
    >
      Get ready, get set...
    </button>
    """
  end

  attr :party, :any, required: true
  attr :battle_state, :map, required: true
  attr :show_dragon_control, :boolean, required: true
  attr :show_end_round, :boolean, required: true

  defp host_round_actions(assigns) do
    ~H"""
    <button
      :if={@party.game_started && @show_end_round}
      id="host-end-round-button"
      type="button"
      class="btn btn-ghost btn-sm"
      phx-click="end_round"
    >
      End round
    </button>
    <button
      :if={(@party.game_started || @party.game_armed) && @party.game_queue != []}
      id="host-next-game-button"
      type="button"
      class="btn btn-outline btn-sm"
      phx-click="skip_to_next_game"
    >
      Next game
    </button>
    <button
      :if={
        @show_dragon_control and @party.game_mode == "recently_knighted" and
          get_in(@battle_state, ["dragon", "status"]) == nil
      }
      id="summon-dragon-button"
      type="button"
      phx-click="summon_dragon"
      class="btn btn-error btn-sm"
    >
      Summon dragon
    </button>
    """
  end

  attr :party, :any, required: true

  defp host_restart_control(assigns) do
    ~H"""
    <button
      :if={
        @party.game_mode == "recently_knighted" and @party.match_status == "complete" and
          not @party.game_started and not @party.game_armed
      }
      id="restart-match-button"
      type="button"
      phx-click="restart_match"
      class="btn btn-outline btn-sm mt-3"
    >
      Restart match
    </button>
    """
  end

  attr :party, :any, required: true
  attr :gamepad_inputs, :any, required: true

  def test_input_monitor(assigns) do
    ~H"""
    <div
      :if={@party.game_mode == "test_mode"}
      class="mt-6 border-t border-warning/20 pt-5 text-left"
    >
      <div class="flex items-center justify-between gap-3">
        <div>
          <p class="text-xs font-black uppercase tracking-[0.2em] text-warning">
            Live controller input
          </p>
          <p class="mt-1 text-sm text-base-content/60">
            Inputs from every player appear here as they happen.
          </p>
        </div>
        <span class="badge badge-warning badge-outline">Test mode</span>
      </div>
      <div id="test-inputs" phx-update="stream" class="mt-4 space-y-2">
        <div class="only:block rounded-xl border border-dashed border-base-content/15 p-4 text-center text-sm text-base-content/50">
          Waiting for player input…
        </div>
        <.controller_input :for={{id, input} <- @gamepad_inputs} id={id} input={input} />
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :input, :map, required: true

  defp controller_input(assigns) do
    ~H"""
    <div
      id={@id}
      class="flex items-center justify-between gap-4 rounded-xl bg-base-100 px-4 py-3 text-sm shadow-sm"
    >
      <div class="min-w-0">
        <p class="font-bold">{@input.username}</p>
        <p class="break-words text-base-content/55">{@input.value}</p>
      </div>
      <span class="shrink-0 rounded-full bg-primary/10 px-2 py-1 text-xs font-black uppercase tracking-wider text-primary">
        {@input.gamepad}
      </span>
    </div>
    """
  end

  attr :member, :map, required: true
  attr :button_class, :string, required: true

  def lobby_clicker(assigns) do
    ~H"""
    <div
      id="game-player-waiting"
      class="flex h-full min-h-0 w-full flex-col items-center justify-center text-center"
    >
      <p class="mb-3 text-sm font-bold text-base-content/55">
        Lobby clicker · no gameplay score
      </p>
      <.gamepad
        id="lobby-click-button"
        type={:button}
        event="lobby_click"
        input="button"
        button_class={@button_class}
      />
      <p class="mt-3 font-mono text-sm font-black text-primary">
        {@member.clicks} total clicks
      </p>
    </div>
    """
  end

  attr :party, :map, required: true

  def host_lobby(assigns) do
    ~H"""
    <div
      id="host-lobby-mode"
      class="grid min-h-64 place-items-center rounded-xl border border-primary/20 bg-primary/5 p-8 text-center"
    >
      <div>
        <.icon name="hero-users" class="mx-auto size-9 text-primary" />
        <p class="mt-3 text-2xl font-black">Back in the lobby</p>
        <.link navigate={~p"/party/#{@party.code}"} class="btn btn-primary mt-5">
          Manage party
        </.link>
      </div>
    </div>
    """
  end

  attr :false_start, :boolean, required: true
  attr :false_start_id, :string, required: true
  attr :false_start_message, :string, required: true
  attr :ready_button_id, :string, required: true
  attr :button_class, :string, required: true

  def player_countdown(assigns) do
    ~H"""
    <div
      id="player-game-countdown"
      class="relative flex h-full min-h-0 w-full flex-col items-center justify-center"
    >
      <p
        :if={@false_start}
        id={@false_start_id}
        class="absolute left-1/2 top-2 z-10 w-max max-w-[calc(100%-1rem)] -translate-x-1/2 rounded-full bg-error/15 px-4 py-2 text-center text-sm font-black text-error"
      >
        {@false_start_message}
      </p>
      <.gamepad
        id={@ready_button_id}
        type={:button}
        event="click"
        input="button"
        button_class={@button_class}
      />
    </div>
    """
  end

  attr :delayed_start, :boolean, required: true

  def player_holding(assigns) do
    ~H"""
    <div
      id="player-game-holding"
      class="grid h-full min-h-64 w-full place-items-center rounded-2xl border-2 border-warning/30 bg-warning/10 p-8 text-center"
    >
      <div>
        <p class="text-xs font-black uppercase tracking-[0.3em] text-warning">Get ready</p>
        <p class="mt-3 text-3xl font-black">Waiting for GO!</p>
        <p :if={@delayed_start} class="mt-2 text-sm text-base-content/60">
          Your button will appear when the round begins.
        </p>
      </div>
    </div>
    """
  end

  attr :member, :map, required: true
  attr :game_mode, :string, required: true
  attr :gamepad_type, :atom, required: true
  attr :event, :string, required: true
  attr :button_class, :string, required: true
  attr :feedback_target, :string, default: nil

  def active_click_stage(assigns) do
    ~H"""
    <div
      id="player-active-click-stage"
      class="relative flex h-full min-h-0 w-full flex-col items-center justify-center"
    >
      <div :if={@game_mode == "click_race"} id="player-click-count" class="w-full text-center">
        <p class="text-xs font-black uppercase tracking-[0.25em] text-base-content/55">
          Clicks this round
        </p>
        <p class="font-mono text-3xl font-black text-primary">
          <span id="player-round-click-total" data-clicks={@member.round_clicks}>
            {@member.round_clicks}
          </span>
        </p>
      </div>
      <.gamepad
        id="game-click-button"
        type={@gamepad_type}
        event={@event}
        input="button"
        full_screen={@game_mode == "test_mode"}
        button_class={@button_class}
        feedback_target={@feedback_target}
      />
    </div>
    """
  end

  attr :result, :map, required: true

  def player_click_result(assigns) do
    ~H"""
    <div
      id="player-click-time"
      class="w-full rounded-2xl border-2 border-success/40 bg-success/15 p-8 text-center"
    >
      <p class="text-xs font-black uppercase tracking-[0.25em] text-success">Your click time</p>
      <p class="mt-3 font-mono text-2xl font-black sm:text-4xl">
        {format_reaction_ms(@result.reaction_ms)}
      </p>
      <p
        :if={@result.false_start}
        id="player-false-start-penalty"
        class="mt-3 font-bold text-error"
      >
        Includes a {format_penalty_ms(@result.penalty_ms)} false-start penalty
      </p>
      <p class="mt-3 text-sm text-base-content/60">The button is closed for this round.</p>
    </div>
    """
  end

  attr :party, :map, required: true

  def join_required(assigns) do
    ~H"""
    <div id="game-join-required" class="w-full rounded-xl bg-base-200 p-8 text-center">
      <p class="text-xl font-bold">Join from the manage screen</p>
      <.link navigate={~p"/party/#{@party.code}"} class="btn btn-primary mt-5">
        Join party
      </.link>
    </div>
    """
  end

  def format_reaction_ms(nil), do: "—"

  def format_reaction_ms(milliseconds) do
    seconds = div(milliseconds, 1_000)
    remainder = rem(milliseconds, 1_000) |> Integer.to_string() |> String.pad_leading(3, "0")
    "#{seconds}.#{remainder}s"
  end

  def format_penalty_ms(milliseconds), do: "#{div(milliseconds, 1_000)}s"

  def format_click_time(datetime) do
    datetime
    |> DateTime.truncate(:millisecond)
    |> Calendar.strftime("%H:%M:%S.%f UTC")
  end

  defp delayed_start?(%{game_mode: game_mode}),
    do: game_mode in ["fastest_finger", "click_race"]

  defp fast_finger_signal?(%{game_started: true, game_mode: "fastest_finger"}, nil), do: true
  defp fast_finger_signal?(_party, _first_click), do: false

  @doc false
  def click_race_winner?(party, %{round_number: round_number, winner_username: username}) do
    not party.game_started and not party.game_armed and party.game_mode == "click_race" and
      round_number == party.round_number and not is_nil(username)
  end

  def click_race_winner?(_party, _round), do: false

  defp display_round_number(%{game_armed: true, round_number: round_number}), do: round_number + 1
  defp display_round_number(party), do: party.round_number

  defp race_avatar_position(_clicks, target) when target <= 0, do: 2
  defp race_avatar_position(clicks, target), do: min(max(clicks / target * 100, 2), 98)

  defp race_progress_percent(_clicks, target) when target <= 0, do: 0
  defp race_progress_percent(clicks, target), do: min(max(clicks / target * 100, 0), 100)

  defp race_progress_class("blue"), do: "bg-blue-600"
  defp race_progress_class("green"), do: "bg-green-600"
  defp race_progress_class("purple"), do: "bg-purple-600"
  defp race_progress_class("orange"), do: "bg-orange-600"
  defp race_progress_class(_color), do: "bg-red-600"

  defp race_avatar_ring_class("blue"), do: "ring-blue-500/35"
  defp race_avatar_ring_class("green"), do: "ring-green-500/35"
  defp race_avatar_ring_class("purple"), do: "ring-purple-500/35"
  defp race_avatar_ring_class("orange"), do: "ring-orange-500/35"
  defp race_avatar_ring_class(_color), do: "ring-red-500/35"
end
