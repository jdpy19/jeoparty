%{
  configs: [
    %{
      name: "default",
      strict: true,
      plugins: [
        {ExDNA.Credo, []},
        {ExSlop, []}
      ]
    }
  ]
}
