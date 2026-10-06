defmodule JeopartyWeb.DeckLive.Edit do
  use JeopartyWeb, :live_view

  alias Jeoparty.Games
  alias Jeoparty.Games.Deck

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-7xl px-4 py-8 sm:px-8">
        <div class="flex flex-col justify-between gap-4 border-b border-base-300 pb-6 sm:flex-row sm:items-end">
          <div>
            <.link navigate={~p"/decks"} class="text-sm font-semibold text-primary">← All decks</.link>
            <h1 class="mt-3 text-3xl font-black tracking-tight">Build your board</h1>
            <p class="mt-1 text-sm text-base-content/55">
              Six categories. Six clues each. Save as you go.
            </p>
          </div>
          <div class="flex flex-wrap items-center gap-3 sm:justify-end">
            <span class={[
              "badge badge-lg",
              @deck.status == "published" && "badge-success",
              @deck.status != "published" && "badge-warning"
            ]}>
              {@deck.status}
            </span>
            <button
              id="save-deck-button"
              form="deck-form"
              type="submit"
              name="action"
              value="save"
              class="btn btn-outline"
            >
              Save draft
            </button>
            <button
              id="publish-deck-button"
              form="deck-form"
              type="submit"
              name="action"
              value="publish"
              class="btn btn-primary"
            >
              Publish deck <.icon name="hero-check" class="size-4" />
            </button>
          </div>
        </div>

        <.form for={@form} id="deck-form" phx-submit="save" class="mt-8">
          <div class="grid gap-4 sm:grid-cols-[1fr_2fr]">
            <.input field={@form[:name]} label="Deck name" required />
            <.input
              field={@form[:description]}
              label="Description"
              placeholder="Optional note for the host"
            />
          </div>
          <div class="mt-4 grid gap-4 sm:grid-cols-2">
            <.input
              field={@form[:final_prompt]}
              type="textarea"
              label="Final Jeopardy clue"
              placeholder="Enter the final clue"
            />
            <.input
              field={@form[:final_response]}
              type="textarea"
              label="Final Jeopardy response"
              placeholder="Enter the accepted response"
            />
          </div>

          <div class="mt-10 overflow-x-auto rounded-2xl border border-base-300 bg-base-200/30 p-3 sm:p-5">
            <div class="grid min-w-[940px] grid-cols-6 gap-3">
              <div :for={category <- @grid} class="space-y-3">
                <.input
                  field={@form[category.name_field]}
                  label={"Category #{category.position}"}
                  placeholder="Category name"
                  required
                />
                <div
                  :for={question <- category.questions}
                  class="rounded-xl border border-base-300 bg-base-100 p-3 shadow-sm"
                >
                  <p class="mb-2 font-mono text-sm font-black text-primary">
                    ${question.point_value}
                  </p>
                  <.input
                    field={@form[question.prompt_field]}
                    type="textarea"
                    label="Clue"
                    placeholder="Enter clue"
                  />
                  <.input
                    field={@form[question.response_field]}
                    type="textarea"
                    label="Response"
                    placeholder="Enter response"
                    class="mt-2"
                  />
                </div>
              </div>
            </div>
          </div>

          <p class="mt-6 text-sm text-base-content/50">
            A question needs both a clue and a response before publishing.
          </p>
        </.form>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    deck = Games.get_deck!(socket.assigns.current_scope, id)
    {:ok, assign_deck(socket, deck)}
  end

  @impl true
  def mount(_params, _session, socket) do
    {:ok, deck} = Games.create_deck(socket.assigns.current_scope, %{"name" => "Untitled deck"})
    {:ok, assign_deck(socket, deck)}
  end

  @impl true
  def handle_event("save", %{"deck" => attrs, "action" => action}, socket) do
    case {Games.save_deck_grid(socket.assigns.deck, attrs), action} do
      {{:ok, deck}, "publish"} ->
        case Games.publish_deck(deck) do
          {:ok, deck} ->
            {:noreply, socket |> assign_deck(deck) |> put_flash(:info, "Deck published.")}

          {:error, :invalid_deck} ->
            {:noreply,
             socket
             |> assign_deck(deck)
             |> put_flash(:error, "Complete all 36 questions before publishing.")}
        end

      {{:ok, deck}, _action} ->
        {:noreply, socket |> assign_deck(deck) |> put_flash(:info, "Draft saved.")}
    end
  end

  defp assign_deck(socket, %Deck{} = deck) do
    deck = Jeoparty.Repo.preload(deck, categories: :questions)

    socket
    |> assign(:deck, deck)
    |> assign(:form, to_form(deck_attrs(deck), as: :deck))
    |> assign(:grid, build_grid())
  end

  defp deck_attrs(deck) do
    base = %{
      "name" => deck.name || "",
      "description" => deck.description || "",
      "final_prompt" => deck.final_prompt || "",
      "final_response" => deck.final_response || ""
    }

    Enum.reduce(1..6, base, fn category_position, attrs ->
      category = Enum.find(deck.categories, &(&1.position == category_position))
      category_name = if category, do: category.name, else: "Category #{category_position}"
      Map.put(attrs, "category_#{category_position}_name", category_name)
    end)
    |> add_question_attrs(deck)
  end

  defp add_question_attrs(attrs, deck) do
    Enum.reduce(1..6, attrs, fn category_position, category_attrs ->
      category = Enum.find(deck.categories, &(&1.position == category_position))
      add_category_question_attrs(category_attrs, category, category_position)
    end)
  end

  defp add_category_question_attrs(attrs, category, category_position) do
    Enum.reduce(1..6, attrs, fn question_position, question_attrs ->
      question = question_at(category, question_position)

      question_attrs
      |> Map.put(
        "question_#{category_position}_#{question_position}_prompt",
        (question && question.prompt) || ""
      )
      |> Map.put(
        "question_#{category_position}_#{question_position}_response",
        (question && question.response) || ""
      )
    end)
  end

  defp question_at(nil, _position), do: nil

  defp question_at(category, position),
    do: Enum.find(category.questions, &(&1.position == position))

  defp build_grid do
    Enum.map(1..6, fn category_position ->
      %{
        position: category_position,
        name_field: :"category_#{category_position}_name",
        questions:
          Enum.map(1..6, fn question_position ->
            %{
              point_value: question_position * 100,
              prompt_field: :"question_#{category_position}_#{question_position}_prompt",
              response_field: :"question_#{category_position}_#{question_position}_response"
            }
          end)
      }
    end)
  end
end
