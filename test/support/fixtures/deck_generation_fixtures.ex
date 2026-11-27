defmodule Jeoparty.DeckGenerationFixtures do
  @moduledoc false

  def generated_deck_payload(proposal_ids \\ []) do
    %{
      "name" => "Party Trivia",
      "description" => "A board inspired by players' topics.",
      "final_prompt" => "This planet is known as the Red Planet.",
      "final_response" => "Mars",
      "categories" =>
        for {category, proposal_id} <- Enum.zip(1..6, proposal_ids ++ List.duplicate(nil, 6)) do
          %{
            "name" => "Category #{category}",
            "proposal_id" => proposal_id,
            "questions" =>
              for position <- 1..6 do
                %{
                  "prompt" => "Clue #{category}-#{position}",
                  "response" => "Answer #{category}-#{position}"
                }
              end
          }
        end
    }
  end

  def generated_response(payload \\ generated_deck_payload()) do
    %{
      "status" => "completed",
      "output" => [
        %{"type" => "reasoning"},
        %{
          "type" => "message",
          "content" => [%{"type" => "output_text", "text" => Jason.encode!(payload)}]
        }
      ]
    }
  end
end
