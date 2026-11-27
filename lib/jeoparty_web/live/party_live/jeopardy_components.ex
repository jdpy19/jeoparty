defmodule JeopartyWeb.PartyLive.JeopardyComponents do
  @moduledoc "Jeopardy host display and player controls."

  use JeopartyWeb, :html

  alias JeopartyWeb.Avatar
  alias JeopartyWeb.PartyLive.{GameComponents, Jeopardy}

  attr :party, :any, required: true
  attr :session, :map, required: true
  attr :active_attempt, :any, default: nil
  attr :late_attempts, :any, required: true
  attr :daily_double, :boolean, default: false
  attr :daily_double_member, :any, default: nil
  attr :daily_double_max_wager, :integer, default: 0
  attr :clue_picker, :any, default: nil
  attr :completed_question_ids, :list, default: []
  attr :scores, :any, required: true
  attr :final_responses, :any, required: true
  attr :final_winners, :list, default: []
  attr :final_standings, :any, required: true
  attr :display_only, :boolean, default: false

  def host_display(assigns) do
    ~H"""
    <div
      id="jeopardy-host-board"
      class={[
        "fixed inset-0 z-30 grid grid-cols-[minmax(13rem,18rem)_minmax(0,1fr)] grid-rows-[auto_minmax(0,1fr)] gap-3 overflow-auto bg-black p-3 shadow-[0_20px_55px_rgba(0,0,0,0.42)] sm:p-5",
        @display_only && "lg:grid-cols-[minmax(18rem,25rem)_minmax(0,1fr)]"
      ]}
    >
      <.host_nav
        :if={not @display_only}
        party={@party}
        session={@session}
        active_attempt={@active_attempt}
      />
      <div :if={@display_only} class="col-span-2 flex items-center justify-between gap-3 text-white">
        <p class="text-lg font-black tracking-tight">{@party.name}</p>
        <p class="text-sm font-bold uppercase tracking-widest text-white/65">
          Round {@party.round_number}
        </p>
      </div>
      <.host_stage
        :if={@session.phase not in ["final_jeopardy", "final_results", "final_winner"]}
        session={@session}
        active_attempt={@active_attempt}
        late_attempts={@late_attempts}
        daily_double={@daily_double}
        daily_double_member={@daily_double_member}
        daily_double_max_wager={@daily_double_max_wager}
        completed_question_ids={@completed_question_ids}
        display_only={@display_only}
      />
      <.final_panel :if={not @display_only} session={@session} responses={@final_responses} />
      <.final_tv_panel :if={@display_only && @session.phase == "final_jeopardy"} session={@session} />
      <.final_results
        :if={@session.phase == "final_results"}
        session={@session}
        responses={@final_responses}
      />
      <.final_winner
        :if={@session.phase == "final_winner"}
        winners={@final_winners}
        standings={@final_standings}
      />
      <.scoreboard clue_picker={@clue_picker} scores={@scores} display_only={@display_only} />
    </div>
    """
  end

  attr :party, :any, required: true
  attr :session, :map, required: true
  attr :active_attempt, :any, default: nil

  defp host_nav(assigns) do
    ~H"""
    <div class="col-span-2 flex items-center justify-between gap-3 text-white">
      <.link
        navigate={~p"/party/#{@party.code}"}
        class="text-sm font-bold text-white/65 hover:text-white"
      >
        Exit display
      </.link>
      <div class="flex flex-wrap items-center justify-end gap-2">
        <button
          id="reveal-jeopardy-answer-button"
          type="button"
          phx-click="reveal_jeopardy_answer"
          disabled={is_nil(@session.current_question) || @session.phase != "clue"}
          class="rounded-lg bg-jeopardy-blue px-3 py-2 text-sm font-black uppercase text-white transition hover:brightness-110 disabled:cursor-not-allowed disabled:opacity-40"
        >
          Reveal answer
        </button>
        <button
          id="skip-jeopardy-question-button"
          type="button"
          phx-click="skip_jeopardy_question"
          disabled={is_nil(@session.current_question)}
          class="rounded-lg bg-jeopardy-gold px-3 py-2 text-sm font-black uppercase text-jeopardy-navy transition hover:brightness-110 disabled:cursor-not-allowed disabled:opacity-40"
        >
          Skip
        </button>
        <button
          :if={@active_attempt}
          id="correct-jeopardy-attempt-button"
          type="button"
          phx-click="resolve_attempt"
          phx-value-attempt-id={@active_attempt.id}
          phx-value-result="correct"
          class="rounded-lg bg-green-600 px-3 py-2 text-sm font-black uppercase text-white transition hover:bg-green-500"
        >Correct</button>
        <button
          :if={@active_attempt}
          id="incorrect-jeopardy-attempt-button"
          type="button"
          phx-click="resolve_attempt"
          phx-value-attempt-id={@active_attempt.id}
          phx-value-result="incorrect"
          class="rounded-lg bg-red-600 px-3 py-2 text-sm font-black uppercase text-white transition hover:bg-red-500"
        >Incorrect</button>
        <button
          id="enter-host-remote-mode"
          type="button"
          phx-click="toggle_host_mobile_mode"
          class="host-remote-mode-button rounded border border-white/30 px-3 py-2 text-sm font-black text-white hover:bg-white/10"
        >Remote mode</button>
      </div>
    </div>
    """
  end

  attr :session, :map, required: true
  attr :active_attempt, :any, default: nil
  attr :late_attempts, :any, required: true
  attr :daily_double, :boolean, default: false
  attr :daily_double_member, :any, default: nil
  attr :daily_double_max_wager, :integer, default: 0
  attr :completed_question_ids, :list, default: []
  attr :display_only, :boolean, default: false

  defp host_stage(assigns) do
    ~H"""
    <%= cond do %>
      <% @session.phase == "daily_double" -> %>
        <.daily_double_reveal
          member={@daily_double_member}
          max_wager={@daily_double_max_wager}
        />
      <% @session.current_question -> %>
        <.clue
          session={@session}
          active_attempt={@active_attempt}
          late_attempts={@late_attempts}
          daily_double={@daily_double}
        />
      <% true -> %>
        <.board
          session={@session}
          completed_question_ids={@completed_question_ids}
          display_only={@display_only}
        />
    <% end %>
    """
  end

  attr :form, :any, required: true
  attr :submitted, :boolean, required: true
  attr :error, :any, default: nil
  attr :max_wager, :integer, required: true
  attr :score, :integer, required: true

  def final_player(%{submitted: true} = assigns) do
    ~H"""
    <.locked
      id="final-response-submitted"
      title="Answer submitted"
      message="Waiting for the host to review your answer."
      highlighted={true}
    />
    """
  end

  def final_player(assigns) do
    ~H"""
    <div
      id="final-jeopardy-player"
      class="jeopardy-surface h-full w-full overflow-y-auto rounded-2xl border-4 border-jeopardy-highlight px-5 py-6 text-jeopardy-cream"
    >
      <div class="mx-auto max-w-md">
        <p class="text-center text-sm font-black uppercase tracking-[0.25em] text-jeopardy-highlight">
          Final Jeopardy
        </p>
        <h2 class="mt-3 text-center text-2xl font-black uppercase">Your wager and answer</h2>
        <p class="mt-2 text-center text-sm text-blue-100/70">
          Watch the TV for the clue. You can wager up to ${@max_wager}.
        </p>
        <div id="final-player-score" class="mt-5 text-center">
          <p class="text-xs font-bold uppercase tracking-widest text-blue-100/70">Your points</p>
          <p class="mt-1 font-mono text-4xl font-black text-jeopardy-highlight">{@score}</p>
        </div>
        <.form
          for={@form}
          id="final-response-form"
          phx-change="change_final_response"
          phx-submit="submit_final_response"
          class="mt-5 space-y-4"
        >
          <.input
            field={@form[:wager]}
            type="number"
            min="0"
            max={@max_wager}
            label="Wager"
            required
            class="h-12 w-full rounded-lg border-2 border-jeopardy-highlight bg-jeopardy-night px-3 text-lg text-jeopardy-cream"
          />
          <.input
            field={@form[:answer]}
            type="textarea"
            label="Your answer"
            maxlength="500"
            required
            class="min-h-24 w-full rounded-lg border-2 border-jeopardy-highlight bg-jeopardy-night p-3 text-lg text-jeopardy-cream"
          />
          <p
            :if={@error}
            id="final-response-error"
            role="alert"
            class="text-sm font-semibold text-red-200"
          >
            {@error}
          </p>
          <.button
            id="submit-final-response"
            class="btn h-14 w-full border-0 bg-jeopardy-highlight font-black uppercase text-jeopardy-ink"
          >Submit answer</.button>
        </.form>
      </div>
    </div>
    """
  end

  attr :member, :any, default: nil
  attr :max_wager, :integer, required: true

  defp daily_double_reveal(assigns) do
    ~H"""
    <div
      id="jeopardy-daily-double-reveal"
      class="jeopardy-slide jeopardy-daily-double-reveal col-start-2 row-start-2 grid min-h-[30rem] place-items-center overflow-hidden border-4 border-jeopardy-gold p-8 text-center text-jeopardy-gold shadow-[0_0_70px_rgba(255,204,0,0.32)]"
    >
      <div class="relative z-10 w-full max-w-3xl">
        <p class="jeopardy-daily-double-title text-5xl font-black uppercase leading-none tracking-tight text-jeopardy-yellow [text-shadow:0_5px_1px_rgba(0,0,0,0.9)] sm:text-7xl">
          Daily Double
        </p>
        <%= if @member do %>
          <p class="mt-8 text-xl font-black uppercase tracking-widest text-jeopardy-cream">
            {@member.username} found it
          </p>
          <p class="mt-2 text-sm font-semibold text-blue-100/70">
            Waiting for a wager up to ${@max_wager}.
          </p>
        <% else %>
          <p class="mt-8 text-sm font-black uppercase tracking-[0.25em] text-white">
            Waiting for the host
          </p>
        <% end %>
      </div>
    </div>
    """
  end

  attr :session, :map, required: true
  attr :active_attempt, :any, default: nil
  attr :late_attempts, :any, required: true
  attr :daily_double, :boolean, default: false

  defp clue(assigns) do
    ~H"""
    <div
      id="jeopardy-current-clue"
      class={[
        "jeopardy-slide jeopardy-clue-stage col-start-2 row-start-2 min-h-[30rem] border-4 border-black p-8 text-center text-jeopardy-yellow shadow-[0_20px_60px_rgba(0,0,0,0.45)]",
        @daily_double && "jeopardy-daily-double"
      ]}
    >
      <div
        :if={@daily_double}
        id="jeopardy-daily-double"
        class="jeopardy-daily-double-banner mx-auto mb-6 w-fit rounded-full border border-jeopardy-highlight/60 bg-jeopardy-highlight/15 px-6 py-3 text-xl font-black uppercase tracking-wide text-jeopardy-hover sm:text-3xl"
      >
        Daily Double · Wager: ${@session.daily_double_wager}
      </div>
      <p class="jeopardy-clue-text mx-auto mt-10 max-w-3xl text-3xl leading-tight text-white [text-shadow:0_3px_1px_rgba(0,0,0,0.9)] sm:text-5xl">
        {@session.current_question.prompt}
      </p>
      <p
        :if={@session.phase == "answer_revealed"}
        id="jeopardy-revealed-answer"
        class="jeopardy-answer-reveal mx-auto mt-8 max-w-2xl border-2 border-jeopardy-gold bg-jeopardy-navy px-4 py-4 text-2xl font-black uppercase text-jeopardy-gold"
      >
        {@session.current_question.response}
      </p>
      <p
        :if={@active_attempt}
        id="jeopardy-first-buzzer"
        class="mx-auto mt-8 w-fit border-2 border-black bg-jeopardy-gold px-6 py-3 text-xl font-black uppercase text-jeopardy-navy"
      >
        {@active_attempt.username} buzzed first
      </p>
      <div id="jeopardy-late-buzzers" phx-update="stream" class="mx-auto mt-3 grid max-w-xl gap-2">
        <p
          :for={{id, attempt} <- @late_attempts}
          id={id}
          class="bg-black/35 px-4 py-2 text-sm font-bold uppercase text-white"
        >
          {attempt.username} buzzed late
        </p>
      </div>
      <p
        :if={@session.phase == "clue" && is_nil(@active_attempt)}
        id="jeopardy-buzzers-open"
        class="mt-8 text-sm font-black uppercase tracking-[0.28em] text-white/75"
      >
        Buzzers open
      </p>
    </div>
    """
  end

  attr :session, :map, required: true
  attr :completed_question_ids, :list, default: []
  attr :display_only, :boolean, default: false

  defp board(assigns) do
    assigns = assign(assigns, :categories, Jeopardy.categories(assigns.session))

    ~H"""
    <div class="col-start-2 row-start-2 overflow-x-auto border border-black bg-black">
      <div
        id="jeopardy-clue-grid"
        class={[
          "jeopardy-board-grid grid min-w-[52rem] grid-cols-6 gap-[3px] bg-black p-[2px]",
          if(@display_only,
            do: "h-full min-h-[32rem] grid-rows-[repeat(7,minmax(0,1fr))]",
            else: "grid-rows-[4.25rem_repeat(6,4.25rem)]"
          )
        ]}
      >
        <div
          :for={category <- @categories}
          class="jeopardy-category jeopardy-tile flex h-full min-w-0 items-center justify-center overflow-hidden bg-jeopardy-blue px-2 py-2 text-center uppercase text-white [overflow-wrap:anywhere]"
          title={category.name}
        >
          {category.name}
        </div>
        <%= for position <- 1..6 do %>
          <%= for category <- @categories do %>
            <% question = Jeopardy.question_at(category, position) %>
            <.dynamic_tag
              tag_name={if(@display_only, do: "div", else: "button")}
              id={"jeopardy-question-#{question.id}"}
              {%{type: if(@display_only, do: nil, else: "button"), disabled: not @display_only && Jeopardy.completed?(question.id, @completed_question_ids)}}
              phx-click={if(@display_only, do: nil, else: "select_question")}
              phx-value-question-id={if(@display_only, do: nil, else: question.id)}
              aria-label={"#{category.name} for $#{question.point_value}"}
              class={[
                "jeopardy-value jeopardy-tile grid h-full w-full place-items-center border-0 bg-jeopardy-blue p-4 text-jeopardy-gold transition duration-150 focus-visible:z-10 focus-visible:outline-4 focus-visible:outline-offset-[-4px] focus-visible:outline-white",
                Jeopardy.completed?(question.id, @completed_question_ids) && "cursor-not-allowed",
                not @display_only && not Jeopardy.completed?(question.id, @completed_question_ids) &&
                  "hover:z-10 hover:brightness-110 active:brightness-90"
              ]}
            >
              <span :if={not Jeopardy.completed?(question.id, @completed_question_ids)}>
                ${question.point_value}
              </span>
            </.dynamic_tag>
          <% end %>
        <% end %>
      </div>
    </div>
    """
  end

  attr :session, :map, required: true

  defp final_tv_panel(assigns) do
    ~H"""
    <section
      id="final-jeopardy-tv"
      class="jeopardy-slide col-start-2 row-start-2 grid place-items-center border-4 border-black p-8 text-center text-white"
    >
      <div>
        <h2 class="text-4xl font-black uppercase tracking-widest text-jeopardy-gold">
          Final Jeopardy
        </h2>
        <p class="mx-auto mt-10 max-w-5xl break-words text-4xl font-bold leading-tight sm:text-6xl lg:text-7xl">
          {@session.deck.final_prompt}
        </p>
        <p class="mt-10 text-lg font-semibold text-white/65">Waiting for players and the host…</p>
        <audio
          id="final-jeopardy-music"
          class="hidden"
          src="https://www.orangefreesounds.com/wp-content/uploads/2014/10/Jeopardy-theme-song.mp3"
          autoplay
          loop
          preload="auto"
          aria-label="Final Jeopardy music"
        ></audio>
      </div>
    </section>
    """
  end

  attr :session, :map, required: true
  attr :responses, :any, required: true

  defp final_results(assigns) do
    ~H"""
    <section
      id="final-jeopardy-results"
      class="col-start-2 row-start-2 overflow-y-auto border-4 border-black bg-jeopardy-blue p-6 text-white sm:p-8"
    >
      <h2 class="text-center text-3xl font-black uppercase tracking-widest text-jeopardy-gold">
        Final Jeopardy results
      </h2>
      <p class="mt-4 text-center text-xl text-white/75">Correct answer</p>
      <p class="mt-2 break-words text-center text-4xl font-black text-jeopardy-gold sm:text-5xl">
        {@session.deck.final_response}
      </p>
      <div id="final-results-list" phx-update="stream" class="mx-auto mt-6 grid max-w-3xl gap-3">
        <div
          :for={{id, response} <- @responses}
          id={id}
          class="rounded-xl border-2 border-jeopardy-gold/40 bg-jeopardy-navy p-4"
        >
          <div class="flex flex-wrap items-center justify-between gap-2">
            <div class="min-w-0">
              <p class="text-2xl font-black">{response.username}</p>
              <img
                :if={is_binary(response.signature) && response.signature != ""}
                id={"final-response-signature-#{response.member_id}"}
                src={response.signature}
                alt={"#{response.username}'s signature"}
                class="mt-2 h-20 max-w-full rounded bg-white object-contain"
              />
            </div>
            <span class={[
              "font-black uppercase",
              if(response.result == "correct", do: "text-green-300", else: "text-red-300")
            ]}>{response.result}</span>
          </div>
          <p class="mt-3 break-words text-2xl font-bold sm:text-3xl">{response.answer}</p>
          <p class="mt-1 text-sm text-blue-100/70">Wager: ${response.wager}</p>
        </div>
      </div>
    </section>
    """
  end

  attr :winners, :list, required: true
  attr :standings, :any, required: true

  defp final_winner(assigns) do
    ~H"""
    <section
      id="final-jeopardy-winner"
      class="col-start-2 row-start-2 grid place-items-center overflow-y-auto border-4 border-black bg-jeopardy-blue p-6 text-center text-white sm:p-10"
    >
      <div>
        <p class="text-sm font-black uppercase tracking-[0.3em] text-jeopardy-gold">Final results</p>
        <h2 class="mt-4 text-4xl font-black uppercase text-jeopardy-gold sm:text-6xl">
          {if(length(@winners) == 1, do: "Winner", else: "Winners")}
        </h2>
        <div class="mt-8 flex flex-wrap justify-center gap-6">
          <div
            :for={winner <- @winners}
            id={"final-winner-#{winner.id}"}
            class="min-w-0 rounded-2xl border-2 border-jeopardy-gold/60 bg-jeopardy-navy p-6"
          >
            <img
              src={Avatar.path(winner.avatar)}
              alt=""
              class="mx-auto size-20 rounded-full border-4 border-jeopardy-gold object-cover"
            />
            <p class="mt-4 break-words text-3xl font-black">{winner.username}</p>
            <img
              :if={is_binary(winner.signature) && winner.signature != ""}
              id={"final-winner-signature-#{winner.id}"}
              src={winner.signature}
              alt={"#{winner.username}'s signature"}
              class="mx-auto mt-4 h-20 max-w-full rounded bg-white object-contain"
            />
            <p class="mt-2 font-mono text-2xl font-black text-jeopardy-gold">{winner.score} points</p>
          </div>
        </div>
        <div
          id="final-standings"
          phx-update="stream"
          class="mx-auto mt-8 grid max-w-2xl gap-2 text-left"
        >
          <div
            :for={{id, player} <- @standings}
            id={id}
            class="flex items-center gap-3 rounded-xl border border-white/15 bg-jeopardy-navy px-4 py-3"
          >
            <span class="w-8 shrink-0 font-mono font-black text-jeopardy-gold">#{player.rank}</span>
            <img
              src={Avatar.path(player.avatar)}
              alt=""
              class="size-10 shrink-0 rounded-full object-cover"
            />
            <span class="min-w-0 flex-1 truncate font-bold">{player.username}</span>
            <span class="shrink-0 font-mono font-black text-jeopardy-gold">{player.score} points</span>
          </div>
        </div>
      </div>
    </section>
    """
  end

  attr :session, :map, required: true
  attr :responses, :any, required: true

  defp final_panel(assigns) do
    ~H"""
    <div
      :if={@session.phase == "final_jeopardy"}
      id="final-jeopardy-host"
      class="jeopardy-slide col-start-2 row-start-2 rounded-lg border-2 border-jeopardy-yellow/50 p-6 text-jeopardy-gold"
    >
      <h3 class="text-center text-2xl font-black uppercase tracking-widest text-jeopardy-highlight">
        Final Jeopardy
      </h3>
      <p class="mt-4 text-center text-xl font-bold">{@session.deck.final_prompt}</p>
      <p class="mt-2 text-center text-sm text-blue-100/65">
        Response: {@session.deck.final_response}
      </p>
      <p class="mt-2 text-center text-sm text-blue-100/65">
        Review wagers and resolve each response.
      </p>
      <div id="final-responses" phx-update="stream" class="mt-5 space-y-2">
        <div id="final-responses-empty" class="hidden only:block text-center text-sm text-blue-100/55">
          Waiting for player responses…
        </div>
        <div
          :for={{id, response} <- @responses}
          id={id}
          class="flex flex-wrap items-center justify-between gap-3 rounded-lg border border-jeopardy-highlight/20 bg-jeopardy-night/80 p-4"
        >
          <div>
            <p class="font-bold text-jeopardy-highlight">{response.username}</p>
            <p class="text-sm text-blue-100/65">Wager: ${response.wager} · {response.answer}</p>
          </div>
          <div class="flex items-center gap-2">
            <span class="badge badge-ghost">{response.result}</span>
            <button
              :if={response.result == "pending"}
              type="button"
              class="btn btn-success btn-sm"
              phx-click="resolve_final_response"
              phx-value-response-id={response.id}
              phx-value-result="correct"
            >Correct</button>
            <button
              :if={response.result == "pending"}
              type="button"
              class="btn btn-error btn-sm"
              phx-click="resolve_final_response"
              phx-value-response-id={response.id}
              phx-value-result="incorrect"
            >Incorrect</button>
          </div>
        </div>
      </div>
    </div>
    """
  end

  attr :clue_picker, :any, default: nil
  attr :scores, :any, required: true
  attr :display_only, :boolean, default: false

  defp scoreboard(assigns) do
    ~H"""
    <div
      id="jeopardy-scoreboard"
      class="col-start-1 row-start-2 min-h-0 overflow-y-auto border-[3px] border-black bg-black p-[3px] text-left text-jeopardy-gold"
    >
      <div
        id="jeopardy-clue-picker"
        class={[
          "mb-[3px] flex items-center gap-3 bg-jeopardy-blue px-4 py-3 text-white",
          @display_only && "py-5"
        ]}
      >
        <img
          :if={@clue_picker}
          src={Avatar.path(@clue_picker.user.avatar)}
          alt=""
          class={[
            "shrink-0 rounded-full border-2 border-jeopardy-gold object-cover",
            if(@display_only, do: "size-14", else: "size-10")
          ]}
        />
        <div class="min-w-0">
          <p class={[
            "font-black uppercase tracking-widest text-jeopardy-gold",
            if(@display_only, do: "text-sm", else: "text-xs")
          ]}>
            Choosing clues
          </p>
          <p class={["truncate font-black", @display_only && "text-3xl"]}>
            {clue_picker_name(@clue_picker)}
          </p>
        </div>
      </div>
      <div class="flex items-center justify-between bg-jeopardy-navy px-4 py-3 text-jeopardy-gold">
        <h3 class="jeopardy-display font-black uppercase tracking-widest text-jeopardy-yellow">
          Contestants
        </h3>
        <span class="text-xs font-black uppercase tracking-widest text-jeopardy-yellow/55">Live scores</span>
      </div>
      <div id="jeopardy-scores" phx-update="stream" class="mt-[3px] grid gap-[3px] bg-black">
        <div id="jeopardy-scores-empty" class="hidden only:block text-sm text-base-content/50">
          Scores appear after the first answer.
        </div>
        <div
          :for={{id, score} <- @scores}
          id={id}
          class="flex items-center justify-between gap-3 bg-jeopardy-blue px-4 py-3 text-white"
        >
          <div class={["flex min-w-0 items-center gap-3", @display_only && "flex-1"]}>
            <img
              src={Avatar.path(score.avatar)}
              alt=""
              class="size-10 shrink-0 rounded-full border-2 border-jeopardy-yellow bg-jeopardy-blue object-cover"
            />
            <div class={["min-w-0", @display_only && "flex-1"]}>
              <p class={["truncate", @display_only && "text-2xl font-bold"]}>
                <span class="mr-2 font-mono font-black text-jeopardy-highlight">#{score.rank}</span>{score.username}
              </p>
              <img
                :if={is_binary(score.signature) && score.signature != ""}
                id={"jeopardy-signature-#{score.id}"}
                src={score.signature}
                alt={"#{score.username}'s signature"}
                class={[
                  "mt-2 max-w-full rounded bg-white object-contain",
                  if(@display_only, do: "h-20 w-full", else: "h-10")
                ]}
              />
            </div>
          </div>
          <span class={["font-mono font-black text-jeopardy-highlight", @display_only && "text-2xl"]}>
            {score.score}
          </span>
        </div>
      </div>
    </div>
    """
  end

  attr :rest, :global, default: %{}

  def player_holding(assigns) do
    ~H"""
    <div
      id="jeopardy-player-holding"
      class="jeopardy-slide grid h-full min-h-64 w-full place-items-center overflow-hidden rounded-2xl border-4 border-black px-6 py-10 text-center text-jeopardy-yellow shadow-[inset_0_0_70px_rgba(0,0,0,0.3)]"
      {@rest}
    >
      <div class="jeopardy-display">
        <p class="text-lg font-black uppercase tracking-[0.22em] text-white sm:text-2xl">
          Get ready for...
        </p>
        <h2 class="mt-3 text-6xl font-black uppercase leading-none tracking-tight text-jeopardy-yellow [text-shadow:0_5px_1px_rgba(0,0,0,0.9)] sm:text-8xl">
          Jeopardy!
        </h2>
        <p class="mt-8 text-sm font-bold uppercase tracking-[0.16em] text-blue-100/70">
          Watch the host screen
        </p>
      </div>
    </div>
    """
  end

  attr :session, :map, required: true
  attr :member, :any, required: true
  attr :daily_double, :boolean, default: false
  attr :daily_double_member, :any, default: nil
  attr :max_wager, :integer, default: 0
  attr :wager_form, :any, required: true
  attr :button_class, :string, required: true

  def player_screen(assigns) do
    ~H"""
    <div
      id="jeopardy-player-view"
      class="flex h-full min-h-0 w-full flex-col items-center justify-center"
    >
      <%= cond do %>
        <% @session.phase == "daily_double" && @session.daily_double_member_id == @member.id -> %>
          <.wager max_wager={@max_wager} form={@wager_form} />
        <% @session.phase == "daily_double" -> %>
          <.locked
            id="daily-double-waiting"
            title="Daily Double"
            message="The host is choosing the player who found it."
          />
        <% @session.phase == "answer_revealed" -> %>
          <.locked
            id="jeopardy-buzzer-closed"
            title="Buzzers closed"
            message="The answer has been revealed."
          />
        <% @daily_double && not is_nil(@session.daily_double_wager) -> %>
          <.locked
            id="daily-double-buzzers-locked"
            title="Daily Double"
            message={"Only #{@daily_double_member.username} may answer."}
            highlighted={true}
          />
        <% @session.phase == "clue" -> %>
          <.gamepad
            id="game-click-button"
            type={:button}
            event="click"
            input="button"
            button_label="Buzz!"
            button_class={@button_class}
          />
        <% true -> %>
          <.locked
            id="jeopardy-buzzer-waiting"
            title="Buzzer locked"
            message="Waiting for the host to select a clue."
          />
      <% end %>
    </div>
    """
  end

  attr :max_wager, :integer, required: true
  attr :form, :any, required: true

  defp wager(assigns) do
    ~H"""
    <div
      id="daily-double-wager"
      class="jeopardy-surface grid h-full w-full place-items-center rounded-2xl border-4 border-jeopardy-highlight px-6 text-center text-jeopardy-cream"
    >
      <div class="w-full max-w-md">
        <p class="text-sm font-black uppercase tracking-[0.3em] text-jeopardy-highlight">
          Daily Double
        </p>
        <h2 class="mt-3 text-3xl font-black uppercase">Make your wager</h2>
        <p class="mt-2 text-sm text-blue-100/65">You can wager up to ${@max_wager}.</p>
        <.form
          for={@form}
          id="daily-double-wager-form"
          phx-submit="submit_daily_double_wager"
          class="mt-6 grid gap-8"
        >
          <div class="grid grid-cols-[minmax(0,1fr)_auto] items-start gap-x-2 gap-y-1 [&_.fieldset]:m-0 [&_.fieldset]:p-0">
            <label for={@form[:wager].id} class="text-sm font-semibold text-jeopardy-highlight">
              Wager
            </label>
            <span aria-hidden="true"></span>
            <.input
              field={@form[:wager]}
              type="number"
              min="0"
              max={@max_wager}
              class="h-16 w-full rounded-lg border-2 border-jeopardy-highlight bg-jeopardy-night px-4 text-center font-mono text-2xl font-black text-jeopardy-cream caret-jeopardy-highlight outline-none focus:ring-4 focus:ring-jeopardy-highlight/25"
            />
            <button
              id="max-daily-double-wager"
              type="button"
              phx-click="max_daily_double_wager"
              class="h-16 rounded-lg border-2 border-jeopardy-highlight bg-jeopardy-night px-5 font-black uppercase text-jeopardy-highlight transition hover:bg-jeopardy-highlight/15 active:scale-[0.98]"
            >Max</button>
          </div>
          <button
            id="submit-daily-double-wager"
            class="h-16 w-full rounded-lg bg-jeopardy-highlight text-xl font-black uppercase tracking-widest text-jeopardy-ink transition hover:bg-jeopardy-hover active:scale-[0.98]"
          >Lock wager</button>
        </.form>
      </div>
    </div>
    """
  end

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :message, :string, required: true
  attr :highlighted, :boolean, default: false

  defp locked(assigns) do
    ~H"""
    <div
      id={@id}
      class={[
        "jeopardy-surface grid h-full w-full place-items-center rounded-2xl border-4 px-6 text-center text-jeopardy-cream",
        if(@highlighted, do: "border-jeopardy-highlight", else: "border-jeopardy-midnight")
      ]}
    >
      <div>
        <.icon
          :if={not @highlighted}
          name="hero-lock-closed"
          class="mx-auto size-10 text-jeopardy-highlight"
        />
        <p class="mt-3 text-3xl font-black uppercase text-jeopardy-highlight">{@title}</p>
        <p class="mt-2 text-sm text-blue-100/65">{@message}</p>
      </div>
    </div>
    """
  end

  defp clue_picker_name(nil), do: "Waiting for a player"
  defp clue_picker_name(member), do: member.username

  attr :party, :any, required: true
  attr :go_timer, :any, default: nil
  attr :go_deadline_at_ms, :integer, default: nil
  attr :jeopardy_session, :any, default: nil
  attr :jeopardy_active_attempt, :any, default: nil
  attr :jeopardy_late_attempts, :any, default: []
  attr :jeopardy_clue_picker, :any, default: nil
  attr :jeopardy_completed_question_ids, :list, default: []
  attr :jeopardy_board_complete, :boolean, default: false
  attr :final_responses, :any, default: []
  attr :final_results_ready, :boolean, default: false
  attr :members, :list, default: []

  def remote_controls(assigns) do
    assigns =
      assign(assigns, :daily_double_ids, Jeopardy.daily_double_ids(assigns.jeopardy_session))

    ~H"""
    <div
      id="host-remote-controls"
      class={[
        "mx-auto w-full max-w-xl space-y-4",
        @party.game_mode == "jeopardy" &&
          "border-4 border-black bg-jeopardy-blue p-4 text-white shadow-[0_20px_60px_rgba(0,0,0,0.45)]"
      ]}
    >
      <%= if @party.game_mode == "jeopardy" && @jeopardy_session do %>
        <div
          id="remote-jeopardy-clue-picker"
          class="flex items-center gap-3 border-2 border-black bg-jeopardy-navy p-3 text-white"
        >
          <img
            :if={@jeopardy_clue_picker}
            src={Avatar.path(@jeopardy_clue_picker.user.avatar)}
            alt=""
            class="size-10 shrink-0 rounded-full border-2 border-jeopardy-gold object-cover"
          />
          <div class="min-w-0">
            <p class="text-xs font-black uppercase tracking-widest text-jeopardy-gold">
              Choosing clues
            </p>
            <p class="truncate font-black">
              {if @jeopardy_clue_picker,
                do: @jeopardy_clue_picker.username,
                else: "Waiting for a player"}
            </p>
          </div>
        </div>
        <%= cond do %>
          <% @jeopardy_session.phase == "board" -> %>
            <div class="mb-4 flex items-center justify-between gap-3">
              <div>
                <p class="text-xs font-black uppercase tracking-[0.25em] text-white/65">
                  Host remote
                </p>
                <h2 class="text-xl font-black uppercase text-white">Choose a clue</h2>
              </div>
              <button
                id="remote-begin-final-jeopardy-button"
                type="button"
                phx-click="begin_final_jeopardy"
                data-confirm={
                  if(@jeopardy_board_complete,
                    do: nil,
                    else: "Start Final Jeopardy and leave the remaining clues unplayed?"
                  )
                }
                class="min-h-12 border-2 border-black bg-jeopardy-gold px-4 font-black uppercase text-jeopardy-navy"
              >
                Final Jeopardy
              </button>
            </div>
            <div
              id="remote-jeopardy-board"
              class="grid grid-cols-3 gap-[3px] bg-black p-[3px] sm:grid-cols-6"
            >
              <%= for category <- Jeopardy.categories(@jeopardy_session) do %>
                <div class="grid gap-[3px] bg-black">
                  <p
                    class="flex h-12 items-center justify-center overflow-hidden bg-jeopardy-blue px-1 text-center text-[0.65rem] font-black uppercase leading-tight text-white"
                    title={category.name}
                  >
                    {category.name}
                  </p>
                  <%= for question <- Jeopardy.questions(category) do %>
                    <button
                      id={"remote-jeopardy-question-#{question.id}"}
                      type="button"
                      phx-click="select_question"
                      phx-value-question-id={question.id}
                      disabled={question.id in @jeopardy_completed_question_ids}
                      aria-label={"#{category.name} for $#{question.point_value}#{if(question.id in @daily_double_ids and question.id not in @jeopardy_completed_question_ids, do: ", Daily Double", else: "")}"}
                      class={[
                        "h-14 min-h-14 border-0 px-1 text-base font-black text-jeopardy-gold transition hover:brightness-110 disabled:text-transparent",
                        if(
                          question.id in @daily_double_ids &&
                            question.id not in @jeopardy_completed_question_ids,
                          do: "bg-jeopardy-navy ring-2 ring-inset ring-jeopardy-gold",
                          else: "bg-jeopardy-blue"
                        )
                      ]}
                    >
                      <span :if={question.id not in @jeopardy_completed_question_ids}>
                        ${question.point_value}
                        <span
                          :if={question.id in @daily_double_ids}
                          class="block text-[0.6rem] font-bold uppercase leading-tight"
                        >Daily Double</span>
                      </span>
                    </button>
                  <% end %>
                </div>
              <% end %>
            </div>
          <% @jeopardy_session.phase == "final_jeopardy" -> %>
            <div id="remote-final-jeopardy-controls" class="grid gap-3">
              <div class="border-2 border-black bg-jeopardy-navy p-5 text-center text-white">
                <p class="text-xs font-black uppercase tracking-[0.25em] text-white/60">
                  Final Jeopardy
                </p>
                <p class="mt-3 text-xl font-black uppercase leading-tight">
                  {@jeopardy_session.deck.final_prompt}
                </p>
                <p class="mt-4 font-black text-jeopardy-gold">
                  {@jeopardy_session.deck.final_response}
                </p>
              </div>
              <div id="remote-final-responses" class="grid gap-3" phx-update="stream">
                <p
                  id="remote-final-responses-empty"
                  class="hidden only:block text-center text-sm text-white/65"
                >
                  Waiting for responses…
                </p>
                <div
                  :for={{id, response} <- @final_responses}
                  id={id}
                  class="border-2 border-black bg-white p-4 text-jeopardy-navy"
                >
                  <p class="font-black">{response.username} · ${response.wager}</p>
                  <p class="mt-1 text-sm">{response.answer}</p>
                  <p :if={response.result != "pending"} class="mt-2 font-black uppercase">
                    {response.result}
                  </p>
                  <div :if={response.result == "pending"} class="mt-3 grid grid-cols-2 gap-2">
                    <button
                      type="button"
                      class="btn btn-success h-14 font-black"
                      phx-click="resolve_final_response"
                      phx-value-response-id={response.id}
                      phx-value-result="correct"
                    >
                      Correct
                    </button>
                    <button
                      type="button"
                      class="btn btn-error h-14 font-black"
                      phx-click="resolve_final_response"
                      phx-value-response-id={response.id}
                      phx-value-result="incorrect"
                    >
                      Incorrect
                    </button>
                  </div>
                </div>
              </div>
              <p :if={not @final_results_ready} class="text-sm text-blue-100/70">
                Wait for every player to submit, then judge each answer.
              </p>
              <button
                id="remote-reveal-final-results"
                type="button"
                phx-click="reveal_final_results"
                disabled={not @final_results_ready}
                class="btn btn-primary w-full"
              >Show results on TV</button>
            </div>
          <% @jeopardy_session.phase == "final_results" -> %>
            <div
              id="remote-final-results-controls"
              class="grid gap-4 rounded-xl bg-jeopardy-navy p-5 text-center"
            >
              <p class="text-xl font-black text-jeopardy-gold">Results are on the TV</p>
              <button
                id="remote-show-final-winner"
                type="button"
                phx-click="reveal_final_winner"
                class="btn btn-primary w-full"
              >Show winner</button>
            </div>
          <% @jeopardy_session.phase == "final_winner" -> %>
            <div
              id="remote-final-winner-controls"
              class="grid gap-4 rounded-xl bg-jeopardy-navy p-5 text-center"
            >
              <p class="text-xl font-black text-jeopardy-gold">Winner is on the TV</p>
              <button
                id="remote-finish-jeopardy"
                type="button"
                phx-click="end_round"
                class="btn btn-primary w-full"
              >End round</button>
            </div>
          <% true -> %>
            <div id="remote-jeopardy-clue-controls" class="grid gap-3">
              <div
                :if={@jeopardy_session.current_question}
                class="border-2 border-black bg-jeopardy-navy p-4 text-center text-white"
              >
                <p class="text-xs font-black uppercase tracking-[0.22em] text-white/60">
                  ${@jeopardy_session.current_question.point_value}
                </p>
                <p class="jeopardy-clue-text mt-2 text-lg leading-tight">
                  {@jeopardy_session.current_question.prompt}
                </p>
              </div>
              <div
                :if={
                  @jeopardy_session.phase == "daily_double" &&
                    is_nil(@jeopardy_session.daily_double_member_id)
                }
                id="remote-daily-double-player-picker"
                class="grid gap-3"
              >
                <p class="text-center text-2xl font-black uppercase tracking-widest">
                  Daily Double
                </p>
                <button
                  :for={member <- @members}
                  id={"remote-daily-double-player-#{member.id}"}
                  type="button"
                  phx-click="assign_daily_double"
                  phx-value-member-id={member.id}
                  class="h-16 border-2 border-black bg-jeopardy-gold text-lg font-black text-jeopardy-navy transition hover:brightness-110"
                >
                  {member.username}
                </button>
              </div>
              <p
                :if={
                  @jeopardy_session.phase == "daily_double" &&
                    not is_nil(@jeopardy_session.daily_double_member_id)
                }
                id="remote-daily-double-wager-waiting"
                class="rounded-lg border border-jeopardy-highlight/35 bg-jeopardy-night/70 p-6 text-center text-lg font-black uppercase"
              >
                Waiting for the wager
              </p>
              <button
                :if={@jeopardy_session.phase == "clue"}
                id="remote-reveal-jeopardy-answer-button"
                type="button"
                phx-click="reveal_jeopardy_answer"
                class="h-20 border-2 border-black bg-jeopardy-gold text-xl font-black uppercase tracking-wide text-jeopardy-navy transition hover:brightness-110"
              >
                Reveal answer
              </button>
              <p
                :if={@jeopardy_session.current_question}
                id="remote-jeopardy-answer"
                class="border-2 border-jeopardy-gold bg-jeopardy-navy p-4 text-center text-xl font-black uppercase text-jeopardy-gold"
              >
                <span class="block text-xs tracking-[0.22em] text-white/60">Answer</span>
                <span class="mt-2 block">{@jeopardy_session.current_question.response}</span>
              </p>
              <p
                :if={@jeopardy_active_attempt}
                id="remote-first-buzzer"
                class="border-2 border-black bg-white p-4 text-center text-lg font-black uppercase text-jeopardy-navy"
              >
                {@jeopardy_active_attempt.username} buzzed first
              </p>
              <div
                id="remote-late-buzzers"
                phx-update="stream"
                class="grid gap-2"
              >
                <p
                  :for={{id, attempt} <- @jeopardy_late_attempts}
                  id={id}
                  class="bg-black/35 px-4 py-3 text-center text-sm font-bold uppercase text-white"
                >
                  {attempt.username} buzzed late
                </p>
              </div>
              <div :if={@jeopardy_active_attempt} class="grid grid-cols-2 gap-3">
                <button
                  id="remote-correct-jeopardy-attempt-button"
                  type="button"
                  phx-click="resolve_attempt"
                  phx-value-attempt-id={@jeopardy_active_attempt.id}
                  phx-value-result="correct"
                  class="btn btn-success h-20 text-xl font-black"
                >
                  Correct
                </button>
                <button
                  id="remote-incorrect-jeopardy-attempt-button"
                  type="button"
                  phx-click="resolve_attempt"
                  phx-value-attempt-id={@jeopardy_active_attempt.id}
                  phx-value-result="incorrect"
                  class="btn btn-error h-20 text-xl font-black"
                >
                  Incorrect
                </button>
              </div>
              <button
                id="remote-skip-jeopardy-question-button"
                type="button"
                phx-click="skip_jeopardy_question"
                class="h-16 border-2 border-jeopardy-gold bg-jeopardy-navy text-lg font-bold text-white transition hover:brightness-110"
              >
                Skip clue
              </button>
            </div>
        <% end %>
      <% else %>
        <div
          :if={@go_timer && @go_deadline_at_ms}
          id="remote-start-countdown"
          class="rounded-2xl bg-warning/15 p-5 text-center ring-2 ring-warning/40"
        >
          <p class="text-xs font-black uppercase tracking-[0.25em] text-warning">
            Round starts in
          </p>
          <span
            id="remote-start-timer"
            phx-hook="RemoteStartTimer"
            phx-update="ignore"
            data-deadline-at-ms={@go_deadline_at_ms}
            class="mt-1 block font-mono text-5xl font-black tabular-nums text-warning"
          >
            --.-
          </span>
        </div>
      <% end %>
      <GameComponents.host_controls
        :if={@party.game_mode != "jeopardy" || @party.game_armed || @party.game_queue != []}
        party={@party}
        show_end_round={false}
        go_timer={@go_timer}
        gamepad_inputs={[]}
        battle_state={@party.battle_state || %{}}
      />
    </div>
    """
  end
end
