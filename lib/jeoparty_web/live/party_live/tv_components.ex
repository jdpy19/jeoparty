defmodule JeopartyWeb.PartyLive.TVComponents do
  @moduledoc "Large-screen lobby and passive game presentation."
  use JeopartyWeb, :html

  alias Jeoparty.Parties

  alias JeopartyWeb.PartyLive.{
    ClickRaceComponents,
    FastestFingerComponents,
    GameComponents,
    JeopardyComponents,
    KnightComponents,
    PartyComponents
  }

  attr :party, :map, required: true
  attr :qr_svg, :string, required: true
  attr :streams, :any, required: true
  attr :member_count, :integer, required: true

  def lobby(assigns) do
    ~H"""
    <section
      id="tv-lobby"
      class="mx-auto flex min-h-dvh max-w-[100rem] flex-col gap-8 p-6 md:p-10 xl:p-14"
    >
      <header class="flex flex-wrap items-end justify-between gap-4 border-b border-base-300 pb-7">
        <div>
          <p class="text-sm font-black uppercase tracking-[0.3em] text-primary">Party lobby</p>
          <h1 class="mt-3 text-5xl font-black tracking-tight md:text-7xl">{@party.name}</h1>
        </div>
        <span class="flex items-center gap-3 text-lg font-semibold text-success"><span class="size-3 animate-pulse rounded-full bg-success"></span>
        Waiting for the host</span>
      </header>
      <div class="grid flex-1 items-start gap-6 lg:grid-cols-[minmax(0,0.8fr)_minmax(0,1.2fr)]">
        <.invite party={@party} qr_svg={@qr_svg} />
        <PartyComponents.leaderboard_card
          members={@streams.members}
          member_count={@member_count}
          class="[&_h2]:text-3xl [&_img]:size-14"
        />
      </div>
    </section>
    """
  end

  attr :party, :map, required: true
  attr :qr_svg, :string, required: true

  defp invite(assigns) do
    ~H"""
    <div class="flex flex-col items-center gap-6 rounded-3xl border border-primary/20 bg-base-100 p-6 text-center shadow-lg xl:p-8">
      <h2 class="text-3xl font-black tracking-tight">Join the party</h2>
      <div
        id="tv-party-qr"
        class="w-full max-w-96 rounded-2xl bg-white p-4 [&_svg]:block [&_svg]:h-auto [&_svg]:w-full"
        aria-label="QR code to join this party"
      >
        {raw(@qr_svg)}
      </div>
      <div>
        <p class="text-sm font-black uppercase tracking-widest text-base-content/55">Party code</p>
        <p
          id="tv-party-code"
          class="mt-2 break-all font-mono text-4xl font-black tracking-[0.12em] text-primary xl:text-5xl"
        >
          {@party.code}
        </p>
      </div>
      <p class="text-lg text-base-content/60">Scan with your phone to join.</p>
    </div>
    """
  end

  attr :context, :map, required: true

  def game(%{context: %{party: %{game_mode: "jeopardy"}, jeopardy_session: session}} = assigns)
      when not is_nil(session) do
    ~H"""
    <section id="tv-game" data-game="jeopardy">
      <JeopardyComponents.host_display
        party={@context.party}
        session={@context.jeopardy_session}
        active_attempt={@context.jeopardy_active_attempt}
        late_attempts={@context.streams.jeopardy_late_attempts}
        daily_double={@context.jeopardy_daily_double}
        daily_double_member={@context.jeopardy_daily_double_member}
        daily_double_max_wager={@context.jeopardy_daily_double_max_wager}
        clue_picker={@context.jeopardy_clue_picker}
        completed_question_ids={@context.jeopardy_completed_question_ids}
        scores={@context.streams.jeopardy_scores}
        final_responses={@context.streams.final_responses}
        final_winners={@context.final_winners}
        final_standings={@context.streams.final_standings}
        display_only={true}
      />
    </section>
    """
  end

  def game(assigns) do
    ~H"""
    <section
      id="tv-game"
      data-game={@context.party.game_mode}
      class="mx-auto flex min-h-dvh max-w-[100rem] flex-col gap-6 p-6 md:p-10"
    >
      <header class="flex flex-wrap items-end justify-between gap-4">
        <div>
          <p class="text-sm font-black uppercase tracking-[0.3em] text-primary">Now playing</p>
          <h1 class="mt-2 text-5xl font-black tracking-tight md:text-7xl">
            {Parties.game_mode_label(@context.party.game_mode)}
          </h1>
        </div>
        <p class="text-xl font-semibold text-base-content/60">
          {@context.party.name} · Round {@context.party.round_number}
        </p>
      </header>
      <GameComponents.round_status
        party={@context.party}
        first_click={@context.first_click}
        latest_round={@context.latest_round}
        display_only={true}
      />
      <.game_content context={@context} />
    </section>
    """
  end

  attr :context, :map, required: true

  defp game_content(%{context: %{party: %{game_mode: "fastest_finger"}}} = assigns) do
    ~H"""
    <FastestFingerComponents.host_results
      party={@context.party}
      first_click={@context.first_click}
      results={@context.streams.fastest_finger_results}
    />
    """
  end

  defp game_content(%{context: %{party: %{game_mode: "click_race"}}} = assigns) do
    ~H"""
    <ClickRaceComponents.host_results
      party={@context.party}
      latest_round={@context.latest_round}
      results={@context.streams.click_race_results}
      display_only={true}
    />
    """
  end

  defp game_content(%{context: %{party: %{game_mode: "recently_knighted"}}} = assigns) do
    ~H"""
    <KnightComponents.arena
      party={@context.party}
      battle_state={@context.party.battle_state}
      display_only={true}
    />
    """
  end

  defp game_content(%{context: %{party: %{game_mode: "test_mode"}}} = assigns) do
    ~H"""
    <GameComponents.test_input_monitor
      party={@context.party}
      gamepad_inputs={@context.streams.gamepad_inputs}
    />
    """
  end

  defp game_content(assigns) do
    ~H"""
    <div
      :if={@context.party.game_started}
      id="tv-game-loading"
      class="grid flex-1 place-items-center text-2xl font-semibold text-base-content/65"
    >
      Getting the game ready…
    </div>
    """
  end
end
