defmodule Jeoparty.Games.DeckGenerationWorker do
  @moduledoc "Queues deck generation independently of the host's LiveView."

  use Oban.Worker,
    queue: :deck_generation,
    max_attempts: 1,
    unique: [period: :infinity, states: :incomplete]

  import Ecto.Query

  alias Jeoparty.Accounts
  alias Jeoparty.Accounts.Scope
  alias Jeoparty.Games.{Deck, DeckGenerator}
  alias Jeoparty.{Parties, Repo}

  def enqueue(%Scope{user: %{id: host_id}}, party) do
    cond do
      not Parties.host?(party, host_id) ->
        {:error, :not_host}

      not DeckGenerator.configured?() ->
        {:error, :missing_api_key}

      Parties.list_category_proposals(party) == [] ->
        {:error, :no_proposals}

      true ->
        %{party_id: party.id, party_code: party.code, host_id: host_id}
        |> new()
        |> Oban.insert()
    end
  end

  def list(%Scope{user: %{id: host_id}}, party) do
    Oban.Job.query(worker: __MODULE__, args: %{party_id: party.id, host_id: host_id})
    |> join(:left, [j], d in Deck,
      on: fragment("?->>'deck_id' = ?::text", j.meta, d.id) and d.host_id == ^host_id
    )
    |> order_by([j], desc: j.id)
    |> select([j, d], %{id: j.id, state: j.state, error: j.meta["error"], deck: d})
    |> Repo.all()
  end

  def pending?(%{state: state}),
    do: state in ~w(available scheduled executing retryable suspended)

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"host_id" => host_id, "party_code" => code}} = job) do
    scope = Scope.for_user(Accounts.get_user!(host_id))

    case DeckGenerator.generate(scope, code, job) do
      {:ok, _deck} ->
        :ok

      {:error, reason} ->
        error = if is_atom(reason), do: Atom.to_string(reason), else: "generation_failed"
        Oban.update_job(job, %{meta: %{"error" => error}})
        {:error, error}
    end
  end
end
