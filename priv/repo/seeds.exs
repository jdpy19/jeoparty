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

host_email = System.get_env("SEED_HOST_EMAIL") || "jacob.ditslear@gmail.com"

host =
  Repo.get_by(User, email: host_email) ||
    if host_email != "jacob.ditslear@gmail.com",
      do: raise("No user found for SEED_HOST_EMAIL: #{host_email}")

host =
  host ||
    Repo.insert!(%User{
      email: host_email,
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

seed_deck = fn name, status, host_id, categories, {final_prompt, final_response} ->
  case Repo.get_by(Deck, name: name, host_id: host_id) do
    %Deck{} = deck ->
      deck

    nil ->
      deck =
        Repo.insert!(%Deck{
          name: name,
          description: "A sample six-category Jeopardy board for testing the game flow.",
          final_prompt: final_prompt,
          final_response: final_response,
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

sample_final =
  {"This word describes a tournament or contest with a series of stages.", "Competition"}

seed_deck.("Sample Jeopardy — Draft", "draft", host.id, categories, sample_final)
seed_deck.("Sample Jeopardy — Published", "published", host.id, categories, sample_final)

party_trivia = [
  {"Animals",
   [
     {"This tallest land animal has a famously long neck.", "Giraffe"},
     {"A group of lions is known by this name.", "Pride"},
     {"This flightless Antarctic bird is an excellent swimmer.", "Penguin"},
     {"This mammal lays eggs and has a duck-like bill.", "Platypus"},
     {"This Australian marsupial produces cube-shaped droppings.", "Wombat"},
     {"This marine animal has three hearts and eight arms.", "Octopus"}
   ]},
  {"Around the House",
   [
     {"This appliance keeps food cold.", "Refrigerator"},
     {"This tool drives a nail into wood.", "Hammer"},
     {"You might use this device to vacuum a carpet.", "Vacuum cleaner"},
     {"This kitchen tool strains water from cooked pasta.", "Colander"},
     {"A thermostat controls this in a home.", "Temperature"},
     {"This unit measures electrical resistance.", "Ohm"}
   ]},
  {"Music",
   [
     {"A standard piano has this many keys.", "88"},
     {"This instrument typically has six strings and can be acoustic or electric.", "Guitar"},
     {"The highest common female singing voice has this name.", "Soprano"},
     {"This symbol raises a musical note by a semitone.", "Sharp"},
     {"This composer wrote The Four Seasons.", "Antonio Vivaldi"},
     {"In music, this Italian word means gradually getting louder.", "Crescendo"}
   ]},
  {"Games",
   [
     {"This board game features properties named Park Place and Boardwalk.", "Monopoly"},
     {"In chess, this piece moves in an L shape.", "Knight"},
     {"This card game asks players to match colors or numbers and shout its name.", "Uno"},
     {"This game involves drawing pictures for teammates to guess.", "Pictionary"},
     {"In backgammon, players move this many checkers each.", "15"},
     {"This chess move simultaneously moves the king and a rook.", "Castling"}
   ]},
  {"Colorful Clues",
   [
     {"Mixing blue and yellow paint traditionally makes this color.", "Green"},
     {"A ruby is typically this color.", "Red"},
     {"This color lies between blue and violet in a rainbow.", "Indigo"},
     {"The skin of a ripe lemon is usually this color.", "Yellow"},
     {"This metal gives the Statue of Liberty its green patina.", "Copper"},
     {"This color is named for a flower and is a pale shade of purple.", "Lavender"}
   ]},
  {"Space",
   [
     {"This star is at the center of our solar system.", "The Sun"},
     {"This planet is known as the Red Planet.", "Mars"},
     {"Earth has this many natural moons.", "One"},
     {"This planet is famous for its prominent rings.", "Saturn"},
     {"The first human to walk on the Moon was this astronaut.", "Neil Armstrong"},
     {"This moon of Saturn has dense clouds and lakes of liquid methane.", "Titan"}
   ]}
]

world_tour = [
  {"Capital Cities",
   [
     {"The capital of France.", "Paris"},
     {"The capital of Japan.", "Tokyo"},
     {"The capital of Canada.", "Ottawa"},
     {"The capital of Brazil.", "Brasília"},
     {"The capital of New Zealand.", "Wellington"},
     {"The capital of Kenya.", "Nairobi"}
   ]},
  {"Landmarks",
   [
     {"This Paris tower was built for the 1889 world's fair.", "Eiffel Tower"},
     {"This ancient amphitheater stands in Rome.", "Colosseum"},
     {"This long defensive structure stretches across northern China.", "Great Wall of China"},
     {"This white marble mausoleum stands in Agra, India.", "Taj Mahal"},
     {"This prehistoric stone circle stands in Wiltshire, England.", "Stonehenge"},
     {"This Inca citadel sits high in the Andes of Peru.", "Machu Picchu"}
   ]},
  {"Rivers & Lakes",
   [
     {"This river flows through London.", "Thames"},
     {"This river flows through Paris.", "Seine"},
     {"This river flows through the Grand Canyon.", "Colorado River"},
     {"This African lake shares its name with a British queen.", "Lake Victoria"},
     {"This river flows through Budapest.", "Danube"},
     {"This Siberian lake is the deepest freshwater lake in the world.", "Lake Baikal"}
   ]},
  {"Flags",
   [
     {"This country's flag features a red maple leaf.", "Canada"},
     {"This country's flag has a red circle on a white background.", "Japan"},
     {"This country's flag features a cedar tree.", "Lebanon"},
     {"This European country's flag has a white cross on a red square.", "Switzerland"},
     {"This country's flag has a dragon on it.", "Bhutan"},
     {"This national flag is famously not rectangular.", "Nepal"}
   ]},
  {"Island Nations",
   [
     {"This Caribbean island nation has Havana as its capital.", "Cuba"},
     {"This country includes the islands of Honshu and Hokkaido.", "Japan"},
     {"This island nation lies southeast of India.", "Sri Lanka"},
     {"Reykjavík is the capital of this island nation.", "Iceland"},
     {"This Mediterranean island nation has Valletta as its capital.", "Malta"},
     {"Antananarivo is the capital of this large African island nation.", "Madagascar"}
   ]},
  {"World Food",
   [
     {"This Italian dish is traditionally made with layers of pasta and sauce.", "Lasagna"},
     {"This Mexican dish is made with a folded or rolled tortilla.", "Taco"},
     {"This Japanese dish consists of vinegared rice with various toppings or fillings.",
      "Sushi"},
     {"This chickpea dip is popular throughout the Middle East.", "Hummus"},
     {"This Spanish rice dish is traditionally cooked in a wide pan.", "Paella"},
     {"This Korean dish is made from fermented vegetables, often cabbage.", "Kimchi"}
   ]}
]

seed_deck.("Party Trivia — Published", "published", host.id, party_trivia, {
  "This 1977 spacecraft passed Jupiter and Saturn before becoming the first to enter interstellar space; it carries a golden record.",
  "Voyager 1"
})

seed_deck.("World Tour — Published", "published", host.id, world_tour, {
  "This landlocked South American country has constitutional and administrative capitals at Sucre and La Paz.",
  "Bolivia"
})

IO.puts("Sample decks are available to #{host.email}.")
