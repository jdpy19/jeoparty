defmodule Jeoparty.Parties.BroadcastCoalescerTest do
  use ExUnit.Case, async: true

  alias Jeoparty.Parties.BroadcastCoalescer

  test "collapses a burst of party refresh requests into one broadcast" do
    party_id = System.unique_integer([:positive])
    Phoenix.PubSub.subscribe(Jeoparty.PubSub, "party:#{party_id}")

    for _request <- 1..20, do: BroadcastCoalescer.request(party_id)

    assert_receive {:changed, ^party_id}, 500
    refute_receive {:changed, ^party_id}, 150
  end
end
