defmodule Jeoparty.Parties.Scoring do
  @moduledoc "Round scoring rules, kept separate so the score can evolve beyond wins."

  def score_round(_party, _winner), do: 1
end
