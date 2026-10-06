defmodule Jeoparty.Parties.BroadcastCoalescer do
  @moduledoc false

  use GenServer

  @flush_after_ms 100

  def start_link(_opts), do: GenServer.start_link(__MODULE__, %{}, name: __MODULE__)

  def request(party_id), do: GenServer.cast(__MODULE__, {:request, party_id})

  @impl GenServer
  def init(state), do: {:ok, state}

  @impl GenServer
  def handle_cast({:request, party_id}, state) do
    case Map.has_key?(state, party_id) do
      true ->
        {:noreply, state}

      false ->
        timer = Process.send_after(self(), {:flush, party_id}, @flush_after_ms)
        {:noreply, Map.put(state, party_id, timer)}
    end
  end

  @impl GenServer
  def handle_info({:flush, party_id}, state) do
    Phoenix.PubSub.broadcast(Jeoparty.PubSub, "party:#{party_id}", {:changed, party_id})
    {:noreply, Map.delete(state, party_id)}
  end
end
