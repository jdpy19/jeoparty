defmodule JeopartyWeb.PartyLive.PartyComponents do
  @moduledoc "Stateless components shared by party lobby and settings screens."

  use JeopartyWeb, :html

  alias Jeoparty.Parties
  alias JeopartyWeb.Avatar

  attr :id, :string, required: true
  attr :tone, :atom, values: [:primary, :success], required: true
  attr :icon, :string, required: true
  attr :eyebrow, :string, required: true
  attr :title, :string, required: true
  attr :subtitle, :string, required: true
  attr :title_id, :string, default: nil
  attr :subtitle_id, :string, default: nil
  attr :class, :any, default: nil
  slot :actions
  slot :body

  def dashboard_panel(assigns) do
    assigns = assign(assigns, :styles, panel_styles(assigns.tone))

    ~H"""
    <section
      id={@id}
      class={[
        "min-w-0 overflow-hidden rounded-2xl border-2 p-5 shadow-sm sm:p-6",
        @styles.panel,
        @class
      ]}
    >
      <div class="flex flex-col gap-5 md:flex-row md:items-center md:justify-between">
        <div class="flex min-w-0 items-center gap-4">
          <span class={[
            "grid size-12 shrink-0 place-items-center rounded-2xl shadow-lg",
            @styles.icon
          ]}>
            <.icon name={@icon} class="size-6" />
          </span>
          <div class="min-w-0">
            <p class={["text-xs font-black uppercase tracking-[0.2em]", @styles.accent]}>
              {@eyebrow}
            </p>
            <h2 id={@title_id} class="mt-1 text-2xl font-black tracking-tight">{@title}</h2>
            <p id={@subtitle_id} class="mt-1 text-sm text-base-content/60">{@subtitle}</p>
          </div>
        </div>
        <div :if={@actions != []} class="flex flex-wrap items-center gap-2 md:justify-end">
          {render_slot(@actions)}
        </div>
      </div>
      <div :if={@body != []} class={["mt-5 border-t pt-5", @styles.divider]}>
        {render_slot(@body)}
      </div>
    </section>
    """
  end

  attr :party, :any, required: true
  attr :queue_count, :integer, required: true
  attr :class, :any, default: nil

  def active_game_card(assigns) do
    assigns =
      assigns
      |> assign(:eyebrow, active_game_eyebrow(assigns.party))
      |> assign(:title, active_game_title(assigns.party))
      |> assign(:subtitle, active_game_subtitle(assigns.party))

    ~H"""
    <.dashboard_panel
      id="active-game-card"
      tone={:success}
      icon="hero-signal"
      eyebrow={@eyebrow}
      title={@title}
      subtitle={@subtitle}
      title_id="active-game-mode"
      subtitle_id="active-game-status"
      class={@class}
    >
      <:actions>
        <button
          id="open-game-screen-link"
          type="button"
          phx-click="open_game_screen"
          class="btn border-success bg-success text-success-content hover:border-success/90 hover:bg-success/90"
        >
          Let’s get started! <.icon name="hero-arrow-right" class="size-4" />
        </button>
        <button
          :if={@party.game_started}
          id="end-round-button"
          type="button"
          phx-click="end_round"
          class="btn btn-outline btn-sm"
        >
          Finish current game
        </button>
        <button
          :if={(@party.game_started || @party.game_armed) && @queue_count > 0}
          id="skip-to-next-game-button"
          type="button"
          phx-click="skip_to_next_game"
          class="btn btn-outline btn-sm"
        >
          Skip to next
        </button>
      </:actions>
    </.dashboard_panel>
    """
  end

  attr :party, :any, required: true
  attr :game_mode_form, :any, required: true
  attr :game_mode_options, :list, required: true
  attr :game_deck_form, :any, required: true
  attr :deck_options, :list, required: true
  attr :development_mode?, :boolean, default: false
  attr :class, :any, default: nil

  def game_setup_card(assigns) do
    ~H"""
    <.dashboard_panel
      id="host-controls"
      tone={:primary}
      icon="hero-play"
      eyebrow="Game setup"
      title="Choose the game"
      subtitle="Add games to the queue in the order you want to play."
      class={@class}
    >
      <:actions>
        <.form
          for={@game_mode_form}
          id="queue-game-form"
          phx-submit="enqueue_game"
          phx-change="select_game_mode"
          class="flex w-full flex-col gap-2 sm:w-auto sm:flex-row sm:items-center"
        >
          <.input
            field={@game_mode_form[:game_mode]}
            type="select"
            options={@game_mode_options}
            aria-label="Game mode"
            class="select select-bordered min-w-48 w-full sm:w-auto"
          />
          <.button id="queue-game-button" class="btn btn-primary w-full sm:w-auto">
            Add to queue
          </.button>
        </.form>
        <button
          :if={@development_mode? && not @party.game_started}
          id="enter-test-mode-button"
          type="button"
          phx-click="enter_test_mode"
          class="btn btn-outline btn-sm"
        >
          Enter Test Mode
        </button>
      </:actions>
      <:body :if={@game_mode_form[:game_mode].value == "jeopardy"}>
        <div class="flex flex-col gap-3 sm:flex-row sm:items-end sm:justify-between">
          <div>
            <p class="text-xs font-black uppercase tracking-[0.2em] text-primary">
              Jeopardy deck
            </p>
            <p class="mt-1 text-sm text-base-content/60">
              Select a published board before choosing Jeopardy.
            </p>
          </div>
          <.form
            for={@game_deck_form}
            id="game-deck-form"
            phx-change="select_deck"
            class="w-full sm:max-w-md"
          >
            <.input
              field={@game_deck_form[:deck_id]}
              type="select"
              options={@deck_options}
              aria-label="Jeopardy deck"
            />
          </.form>
        </div>
      </:body>
      <:body :if={@party.game_started || @party.game_armed}>
        <div class="flex flex-wrap items-center justify-between gap-3">
          <p class="text-sm font-semibold text-base-content/65">
            Canceling returns everyone to the lobby.
          </p>
          <button
            id="cancel-game-button"
            type="button"
            phx-click="cancel_game"
            class="btn btn-ghost btn-sm text-error"
          >
            Cancel current game
          </button>
        </div>
      </:body>
    </.dashboard_panel>
    """
  end

  attr :party, :any, required: true
  attr :queue, :any, required: true
  attr :queue_count, :integer, required: true
  attr :class, :any, default: nil

  def game_queue_card(assigns) do
    ~H"""
    <section
      id="game-queue-card"
      class={[
        "card min-w-0 overflow-hidden border border-primary/20 bg-primary/5 shadow-sm",
        @class
      ]}
    >
      <div class="card-body p-4 sm:p-8">
        <div class="flex items-center justify-between gap-3">
          <div class="min-w-0">
            <h2 class="text-xl font-bold">Game queue</h2>
            <p class="text-sm text-base-content/55">Games play in this order.</p>
          </div>
          <span
            id="game-queue-count"
            class="shrink-0 rounded-full bg-primary/10 px-3 py-1 text-xs font-bold text-primary"
          >
            {@queue_count} queued
          </span>
        </div>
        <div id="game-queue" phx-update="stream" class="mt-5 grid gap-2">
          <div
            id="game-queue-empty"
            class="hidden only:block rounded-xl border border-dashed border-primary/20 p-5 text-center text-sm text-base-content/50"
          >
            Add a game to build your party playlist.
          </div>
          <div
            :for={{id, item} <- @queue}
            id={id}
            class="flex min-w-0 items-center gap-3 rounded-xl border border-base-content/10 bg-base-100/70 px-4 py-3"
          >
            <span class="grid size-8 shrink-0 place-items-center rounded-full bg-primary/10 font-mono text-sm font-black text-primary">
              {item.position}
            </span>
            <span class="min-w-0 flex-1 truncate font-bold">
              {Parties.game_mode_label(item.mode)}
            </span>
            <button
              id={"remove-queued-game-#{item.index}"}
              type="button"
              phx-click="remove_queued_game"
              phx-value-index={item.index}
              class="btn btn-ghost btn-sm text-error"
              aria-label={"Remove #{Parties.game_mode_label(item.mode)} from queue"}
            >
              <.icon name="hero-x-mark" class="size-4" />
            </button>
          </div>
        </div>
        <button
          :if={not @party.game_started && not @party.game_armed && @queue_count > 0}
          id="prepare-next-game-button"
          type="button"
          phx-click="prepare_next_game"
          class="btn btn-primary btn-sm mt-4"
        >
          Prepare next game
        </button>
      </div>
    </section>
    """
  end

  attr :winners, :any, required: true
  attr :class, :any, default: nil

  def leaderboard_card(assigns) do
    ~H"""
    <section
      id="leaderboard-card"
      class={[
        "card min-w-0 overflow-hidden border border-warning/30 bg-warning/5 shadow-sm",
        @class
      ]}
    >
      <div class="card-body p-4 sm:p-8">
        <div class="mb-5">
          <h2 class="text-xl font-bold">Leaderboard</h2>
          <p class="text-sm text-base-content/55">Players ranked by rounds won.</p>
        </div>
        <div id="round-winners" phx-update="stream" class="flex flex-col gap-3">
          <div
            id="round-winners-empty"
            class="hidden only:block rounded-xl border border-dashed border-base-300 p-6 text-center text-base-content/50"
          >
            No completed rounds yet.
          </div>
          <div
            :for={{id, winner} <- @winners}
            id={id}
            class="flex min-w-0 items-center gap-3 rounded-xl border border-warning/20 bg-base-100 p-3"
          >
            <div class="grid size-9 shrink-0 place-items-center rounded-full bg-warning/15 font-mono font-bold text-warning">
              {winner.rank}
            </div>
            <img
              src={Avatar.path(winner.avatar)}
              alt={winner.username}
              class="size-10 rounded-full object-cover"
            />
            <div class="min-w-0 flex-1 overflow-hidden">
              <p class="truncate font-semibold">{winner.username}</p>
              <p class="text-xs text-base-content/55">{winner.score} points from won rounds</p>
            </div>
            <div class="text-right">
              <p class="font-mono text-xl font-black text-warning">{winner.wins}</p>
              <p class="text-[0.65rem] font-bold uppercase tracking-wider text-base-content/50">
                wins
              </p>
            </div>
          </div>
        </div>
      </div>
    </section>
    """
  end

  attr :members, :any, required: true
  attr :member_count, :integer, required: true
  attr :class, :any, default: nil

  def lobby_members_card(assigns) do
    ~H"""
    <section
      id="lobby-members-card"
      class={[
        "card min-w-0 overflow-hidden border border-base-300 bg-base-100 shadow-sm",
        @class
      ]}
    >
      <div class="card-body p-4 sm:p-8">
        <div class="mb-5 flex items-center justify-between gap-3">
          <h2 class="text-xl font-bold">Lobby members</h2>
          <span id="lobby-member-count" class="text-sm text-base-content/55">{@member_count}</span>
        </div>
        <div id="lobby-members" phx-update="stream" class="flex flex-col gap-3">
          <div
            id="lobby-members-empty"
            class="hidden only:block rounded-xl border border-dashed border-base-300 p-6 text-center text-base-content/50"
          >
            Waiting for players to join.
          </div>
          <div
            :for={{id, member} <- @members}
            id={id}
            class="flex min-w-0 items-center gap-3 rounded-xl border border-base-300 bg-base-100 p-3"
          >
            <img
              src={Avatar.path(member.user.avatar)}
              alt=""
              class="size-10 shrink-0 rounded-full object-cover"
            />
            <p class="truncate font-semibold">{member.username}</p>
          </div>
        </div>
      </div>
    </section>
    """
  end

  attr :proposals, :any, required: true
  attr :class, :any, default: nil

  def category_proposals_card(assigns) do
    ~H"""
    <section
      id="category-proposals-card"
      class={[
        "card min-w-0 overflow-hidden border border-base-300 bg-base-100 shadow-sm",
        @class
      ]}
    >
      <div class="card-body p-4 sm:p-8">
        <div class="mb-5">
          <h2 class="text-xl font-bold">Proposed categories</h2>
          <p class="text-sm text-base-content/55">Ideas from your players.</p>
        </div>
        <div id="category-proposals" phx-update="stream" class="flex flex-col gap-3">
          <div
            id="category-proposals-empty"
            class="hidden only:block rounded-xl border border-dashed border-base-300 p-6 text-center text-base-content/50"
          >
            No categories proposed yet.
          </div>
          <div
            :for={{id, proposal} <- @proposals}
            id={id}
            class="min-w-0 rounded-xl border border-base-300 bg-base-100 p-3"
          >
            <p class="break-words font-semibold">{proposal.category}</p>
            <p class="mt-1 text-sm text-base-content/55">{proposal.member.username}</p>
          </div>
        </div>
      </div>
    </section>
    """
  end

  attr :rounds, :any, required: true
  attr :class, :any, default: nil

  def round_history_card(assigns) do
    ~H"""
    <section class={[
      "card min-w-0 overflow-hidden border border-base-300 bg-base-100 shadow-sm",
      @class
    ]}>
      <div class="card-body p-4 sm:p-8">
        <div class="mb-5">
          <h2 class="text-xl font-bold">Round history</h2>
          <p class="text-sm text-base-content/55">Every completed and in-progress round.</p>
        </div>
        <div id="round-history" phx-update="stream" class="space-y-2">
          <div
            id="round-history-empty"
            class="hidden only:block rounded-xl border border-dashed border-base-300 p-6 text-center text-base-content/50"
          >
            No rounds yet.
          </div>
          <div
            :for={{id, round} <- @rounds}
            id={id}
            class="flex min-w-0 items-center gap-3 rounded-xl border border-base-300 p-3"
          >
            <span class="shrink-0 font-mono font-bold text-primary">#{round.round_number}</span>
            <span class="min-w-0 truncate text-sm text-base-content/55">
              {Parties.game_mode_label(round.game_mode)}
            </span>
            <span class="ml-auto flex min-w-0 items-center gap-2 truncate font-semibold">
              <span
                :if={round.winner_team}
                id={"round-winner-team-#{round.id}"}
                data-team={round.winner_team}
                class={[
                  "rounded-full px-3 py-1 text-xs font-black uppercase tracking-wider text-white",
                  winner_team_class(round.winner_team)
                ]}
              >
                {round.winner_team} team
              </span>
              <img
                :if={round.winner_username}
                src={Avatar.path(round.winner_avatar)}
                alt={round.winner_username}
                class="size-8 rounded-full object-cover"
              />
              <span
                :if={is_nil(round.winner_team) && is_nil(round.winner_username)}
                class="text-base-content/50"
              >
                -
              </span>
            </span>
          </div>
        </div>
      </div>
    </section>
    """
  end

  defp winner_team_class("red"), do: "bg-red-600"
  defp winner_team_class("blue"), do: "bg-blue-600"
  defp winner_team_class(_team), do: "bg-base-content"

  defp panel_styles(:primary) do
    %{
      panel: "border-primary/20 bg-primary/5",
      icon: "bg-primary text-primary-content shadow-primary/20",
      accent: "text-primary",
      divider: "border-primary/15"
    }
  end

  defp panel_styles(:success) do
    %{
      panel: "border-success/20 bg-success/5",
      icon: "bg-success text-success-content shadow-success/20",
      accent: "text-success",
      divider: "border-success/15"
    }
  end

  defp active_game_eyebrow(%{game_started: true}), do: "Active game"
  defp active_game_eyebrow(%{game_armed: true}), do: "Active game"
  defp active_game_eyebrow(%{game_queue: [_ | _]}), do: "On deck"
  defp active_game_eyebrow(_party), do: "Active game"

  defp active_game_title(%{game_started: true, game_mode: mode}),
    do: Parties.game_mode_label(mode)

  defp active_game_title(%{game_armed: true, game_mode: mode}),
    do: Parties.game_mode_label(mode)

  defp active_game_title(%{game_queue: [mode | _]}), do: Parties.game_mode_label(mode)
  defp active_game_title(_party), do: "No game queued"

  defp active_game_subtitle(%{game_started: true, round_number: round_number}),
    do: "In progress · Round #{round_number}"

  defp active_game_subtitle(%{game_armed: true, round_number: round_number}),
    do: "Ready to start · Round #{round_number}"

  defp active_game_subtitle(%{game_queue: [_ | _]}), do: "Ready to start from the game queue."
  defp active_game_subtitle(_party), do: "Choose a game to build the queue."

  attr :members, :any, required: true
  attr :member_count, :integer, required: true
  attr :host?, :boolean, default: false
  attr :current_user_id, :integer, required: true
  attr :class, :any, default: nil

  def party_roster(assigns) do
    ~H"""
    <section class={[
      "card min-w-0 overflow-hidden border border-base-300 bg-base-100 shadow-xl shadow-primary/5",
      @class
    ]}>
      <div class="card-body p-4 sm:p-8">
        <div class="mb-5 flex items-center justify-between gap-3">
          <div class="min-w-0">
            <h2 class="text-xl font-bold">Our party</h2>
            <p class="text-sm text-base-content/55">Live roster and scores</p>
          </div>
          <div class="flex shrink-0 items-center gap-2">
            <span id="player-count" class="badge badge-primary badge-outline">
              {@member_count} players
            </span>
            <span class="badge badge-success badge-outline gap-1">
              <span class="size-1.5 rounded-full bg-success"></span>Live
            </span>
          </div>
        </div>

        <div
          id="party-members"
          phx-update="stream"
          class="party-leaderboard grid grid-cols-1 gap-3"
        >
          <div
            id="party-members-empty"
            class="hidden only:block rounded-xl border border-dashed border-base-300 p-8 text-center text-base-content/50"
          >
            Waiting for players to join...
          </div>
          <div
            :for={{id, member} <- @members}
            id={id}
            class="party-leaderboard-row flex min-w-0 items-center gap-3 rounded-xl border border-base-300 bg-base-200/40 p-3 transition hover:border-primary/30 hover:bg-primary/5 sm:p-4"
          >
            <div class="grid size-9 shrink-0 place-items-center rounded-full bg-primary/10 font-mono text-sm font-bold text-primary">
              {member.rank}
            </div>
            <div class="size-10 shrink-0 overflow-hidden rounded-full bg-primary/15">
              <img
                src={Avatar.path(member.user.avatar)}
                alt={member.username}
                class="size-full object-cover"
              />
            </div>
            <div class="min-w-0 flex-1">
              <p class="truncate font-semibold">{member.username}</p>
              <p class="flex flex-wrap items-center gap-x-2 text-xs font-semibold text-base-content/50">
                <span><strong class="font-mono text-primary">{member.clicks}</strong> clicks</span>
                <span aria-hidden="true">·</span>
                <span><strong class="font-mono text-warning">{member.score}</strong> score</span>
              </p>
            </div>
            <div class="ml-auto flex shrink-0 items-center gap-3">
              <button
                :if={not @host?}
                id={"click-button-#{member.id}"}
                type="button"
                class="btn btn-primary btn-sm"
                phx-click="click"
                phx-value-member-id={member.id}
                disabled={member.user_id != @current_user_id}
              >
                Click!
              </button>
              <button
                :if={@host?}
                id={"kick-button-#{member.id}"}
                type="button"
                class="btn btn-ghost btn-sm text-error"
                phx-click="kick"
                phx-value-member-id={member.id}
              >
                <.icon name="hero-user-minus" class="size-4" /> Kick & ban
              </button>
            </div>
          </div>
        </div>
      </div>
    </section>
    """
  end

  attr :members, :any, required: true
  attr :member_count, :integer, required: true
  attr :class, :any, default: nil

  def banned_roster(assigns) do
    ~H"""
    <section
      :if={@member_count > 0}
      id="banned-player-roster"
      class={[
        "rounded-2xl border border-error/20 bg-base-100 p-5 shadow-sm sm:p-7",
        @class
      ]}
    >
      <div class="flex items-start justify-between gap-4">
        <div>
          <h2 class="text-xl font-black">Banned players</h2>
          <p class="mt-1 text-sm text-base-content/55">
            Kicked players cannot rejoin this party until you unban them.
          </p>
        </div>
        <span id="banned-player-count" class="badge badge-error badge-outline shrink-0">
          {@member_count} banned
        </span>
      </div>

      <div id="banned-players" phx-update="stream" class="mt-5 grid gap-3">
        <div
          :for={{id, member} <- @members}
          id={id}
          class="flex min-w-0 items-center gap-3 rounded-xl border border-error/15 bg-error/5 p-3 sm:p-4"
        >
          <img
            src={Avatar.path(member.user.avatar)}
            alt=""
            class="size-10 shrink-0 rounded-full bg-base-200 object-cover"
          />
          <div class="min-w-0 flex-1">
            <p class="truncate font-bold">{member.username}</p>
            <p class="text-xs text-base-content/50">Blocked from this party</p>
          </div>
          <button
            id={"unban-button-#{member.id}"}
            type="button"
            phx-click="unban"
            phx-value-member-id={member.id}
            class="btn btn-outline btn-sm shrink-0"
          >
            <.icon name="hero-user-plus" class="size-4" /> Unban
          </button>
        </div>
      </div>
    </section>
    """
  end
end
