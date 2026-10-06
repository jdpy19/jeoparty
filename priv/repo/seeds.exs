# Script for populating the database. You can run it as:
#
#     mix run priv/repo/seeds.exs
#
# Inside the script, you can read and write to any of your
# repositories directly:
#
#     Jeoparty.Repo.insert!(%Jeoparty.SomeSchema{})
#
# We recommend using the bang functions (`insert!`, `update!`
# and so on) as they will fail if something goes wrong.

alias Jeoparty.Accounts.User
alias Jeoparty.Games.{Category, Deck, Question}
alias Jeoparty.Repo

host =
  Repo.get_by(User, email: "jake@ditsbits.com") ||
    Repo.insert!(%User{
      email: "jake@ditsbits.com",
      username: "Jake",
      avatar: "lion_formal",
      confirmed_at: DateTime.utc_now() |> DateTime.truncate(:second)
    })

categories = [
  {"World Geography",
   [
     {"This river runs through Egypt and empties into the Mediterranean Sea.", "The Nile"},
     {"The capital of Australia is this inland city.", "Canberra"},
     {"This country is shaped like a boot.", "Italy"},
     {"The world's largest hot desert is this one.", "The Sahara"},
     {"This mountain range includes Mount Everest.", "The Himalayas"},
     {"This ocean is the largest on Earth.", "The Pacific Ocean"}
   ]},
  {"Science Lab",
   [
     {"This gas makes up most of Earth's atmosphere.", "Nitrogen"},
     {"The chemical symbol for gold is this.", "Au"},
     {"This force keeps planets in orbit around the Sun.", "Gravity"},
     {"A caterpillar becomes this insect after metamorphosis.", "A butterfly"},
     {"This organ pumps blood through the human body.", "The heart"},
     {"Water freezes at this temperature on the Celsius scale.", "0 degrees"}
   ]},
  {"Words & Books",
   [
     {"This punctuation mark ends a direct question.", "A question mark"},
     {"A word with the opposite meaning of another word is this.", "An antonym"},
     {"This Shakespeare play features the star-crossed lovers Romeo and Juliet.",
      "Romeo and Juliet"},
     {"The prefix 'bi-' means this number.", "Two"},
     {"This is the main character of a story.", "The protagonist"},
     {"The Odyssey is traditionally attributed to this Greek poet.", "Homer"}
   ]},
  {"History Hour",
   [
     {"The pyramids at Giza were built in this ancient country.", "Egypt"},
     {"This ship sank on its maiden voyage in 1912.", "The Titanic"},
     {"The United States declared independence in this year.", "1776"},
     {"This wall divided Berlin during the Cold War.", "The Berlin Wall"},
     {"The Magna Carta was signed in this country.", "England"},
     {"This civil rights leader delivered the 'I Have a Dream' speech.", "Martin Luther King Jr."}
   ]},
  {"Pop Culture",
   [
     {"This fictional wizard attends Hogwarts.", "Harry Potter"},
     {"The Beatles came from this English city.", "Liverpool"},
     {"This animated cowboy is a friend of Buzz Lightyear.", "Woody"},
     {"The One Ring is central to this fantasy story.", "The Lord of the Rings"},
     {"This superhero's alter ego is Bruce Wayne.", "Batman"},
     {"The TV sitcom Friends is set primarily in this U.S. city.", "New York City"}
   ]},
  {"Food for Thought",
   [
     {"This fruit is traditionally used to make guacamole.", "The avocado"},
     {"Sushi is a cuisine associated with this country.", "Japan"},
     {"This spice gives many curries their yellow color.", "Turmeric"},
     {"Mozzarella and tomato are classic ingredients in this salad.", "Caprese salad"},
     {"This grain is the main ingredient in risotto.", "Rice"},
     {"A baker uses yeast to help bread do this.", "Rise"}
   ]}
]

seed_deck = fn name, status, host_id, categories ->
  case Repo.get_by(Deck, name: name, host_id: host_id) do
    %Deck{} = deck ->
      deck

    nil ->
      deck =
        Repo.insert!(%Deck{
          name: name,
          description: "A sample six-category Jeopardy board for testing the game flow.",
          final_prompt: "This word describes a tournament or contest with a series of stages.",
          final_response: "What is a competition?",
          status: status,
          host_id: host_id
        })

      Enum.with_index(categories, 1)
      |> Enum.each(fn {{category_name, questions}, category_position} ->
        category =
          Repo.insert!(%Category{
            deck_id: deck.id,
            name: category_name,
            position: category_position
          })

        Enum.with_index(questions, 1)
        |> Enum.each(fn {{prompt, response}, question_position} ->
          Repo.insert!(%Question{
            category_id: category.id,
            prompt: prompt,
            response: response,
            point_value: question_position * 100,
            position: question_position
          })
        end)
      end)

      deck
  end
end

seed_deck.("Sample Jeopardy — Draft", "draft", host.id, categories)
seed_deck.("Sample Jeopardy — Published", "published", host.id, categories)
