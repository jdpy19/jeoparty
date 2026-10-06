defmodule JeopartyWeb.Avatar do
  @moduledoc false

  @avatar_dir "/images/avatars"
  @default_collection "game_show"

  @collections [
    {"Game Show Animals", @default_collection, "",
     [
       {"Lion", "lion_formal", "01_lion_formal.png"},
       {"Fox", "fox_formal", "02_fox_formal.png"},
       {"Owl", "owl_formal", "03_owl_formal.png"},
       {"Bear", "bear_formal", "04_bear_formal.png"},
       {"Wolf", "wolf_formal", "05_wolf_formal.png"},
       {"Stag", "stag_formal", "06_stag_formal.png"},
       {"Tiger", "tiger_formal", "07_tiger_formal.png"},
       {"Eagle", "eagle_formal", "08_eagle_formal.png"},
       {"Fox", "fox_feminine", "09_fox_feminine.png"},
       {"Lioness", "lioness_feminine", "10_lioness_feminine.png"},
       {"Owl", "owl_feminine", "11_owl_feminine.png"},
       {"Rabbit", "rabbit_feminine", "12_rabbit_feminine.png"},
       {"Panther", "panther_feminine", "13_panther_feminine.png"},
       {"Swan", "swan_feminine", "14_swan_feminine.png"},
       {"Deer", "deer_feminine", "15_deer_feminine.png"},
       {"Wolf", "wolf_feminine", "16_wolf_feminine.png"}
     ]},
    {"Fruit Friends", "fruit_friends", "fruit_friends",
     [
       {"Strawberry Bear", "strawberry_bear", "01_strawberry_bear.png"},
       {"Banana Monkey", "banana_monkey", "02_banana_monkey.png"},
       {"Blueberry Bunny", "blueberry_bunny", "03_blueberry_bunny.png"},
       {"Orange Fox", "orange_fox", "04_orange_fox.png"},
       {"Apple Cat", "apple_cat", "05_apple_cat.png"},
       {"Grape Mouse", "grape_mouse", "06_grape_mouse.png"},
       {"Lemon Chick", "lemon_chick", "07_lemon_chick.png"},
       {"Pear Penguin", "pear_penguin", "08_pear_penguin.png"},
       {"Kiwi Koala", "kiwi_koala", "09_kiwi_koala.png"},
       {"Watermelon Frog", "watermelon_frog", "10_watermelon_frog.png"},
       {"Peach Pig", "peach_pig", "11_peach_pig.png"},
       {"Pineapple Hedgehog", "pineapple_hedgehog", "12_pineapple_hedgehog.png"},
       {"Cherry Hamster", "cherry_hamster", "13_cherry_hamster.png"},
       {"Coconut Otter", "coconut_otter", "14_coconut_otter.png"},
       {"Mango Dog", "mango_dog", "15_mango_dog.png"},
       {"Raspberry Raccoon", "raspberry_raccoon", "16_raspberry_raccoon.png"},
       {"Avocado Turtle", "avocado_turtle", "17_avocado_turtle.png"},
       {"Plum Owl", "plum_owl", "18_plum_owl.png"}
     ]}
  ]

  @legacy_paths %{
    "owl" => "03_owl_formal.png",
    "fox" => "02_fox_formal.png",
    "penguin" => "07_tiger_formal.png",
    "lion" => "01_lion_formal.png",
    "tiger" => "07_tiger_formal.png",
    "bear" => "04_bear_formal.png",
    "panda" => "04_bear_formal.png",
    "koala" => "05_wolf_formal.png",
    "raccoon" => "02_fox_formal.png",
    "cat" => "09_fox_feminine.png",
    "dog" => "05_wolf_formal.png",
    "rabbit" => "12_rabbit_feminine.png",
    "frog" => "14_swan_feminine.png",
    "octopus" => "13_panther_feminine.png",
    "llama" => "06_stag_formal.png",
    "flamingo" => "14_swan_feminine.png"
  }

  def collection_options,
    do: Enum.map(@collections, fn {label, key, _directory, _avatars} -> {label, key} end)

  def collection_for(avatar_key) do
    case Enum.find(@collections, &avatar_in_collection?(&1, avatar_key)) do
      {_label, key, _directory, _avatars} -> key
      nil -> @default_collection
    end
  end

  defp avatar_in_collection?({_label, _key, _directory, avatars}, avatar_key),
    do: Enum.any?(avatars, fn {_label, key, _file} -> key == avatar_key end)

  def options(collection_key) do
    {_label, _key, directory, avatars} = collection(collection_key)

    Enum.map(avatars, fn {label, key, file} ->
      {label, key, path_for_file(directory, file)}
    end)
  end

  def path(key) do
    case find_avatar(key) do
      {_label, _avatar, directory, file} -> path_for_file(directory, file)
      nil -> path_for_file("", Map.get(@legacy_paths, key, "03_owl_formal.png"))
    end
  end

  defp collection(key) do
    Enum.find(@collections, fn {_label, collection_key, _directory, _avatars} ->
      collection_key == key
    end) || hd(@collections)
  end

  defp find_avatar(key) do
    Enum.find_value(@collections, &find_avatar_in_collection(&1, key))
  end

  defp find_avatar_in_collection({_label, _key, directory, avatars}, key) do
    case Enum.find(avatars, fn {_label, avatar, _file} -> avatar == key end) do
      {label, avatar, file} -> {label, avatar, directory, file}
      nil -> nil
    end
  end

  defp path_for_file("", file), do: @avatar_dir <> "/" <> file
  defp path_for_file(directory, file), do: @avatar_dir <> "/" <> directory <> "/" <> file
end
