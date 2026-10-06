[
  layers: [
    web: "JeopartyWeb.*",
    domain: [
      "Jeoparty.Accounts",
      "Jeoparty.Accounts.*",
      "Jeoparty.Games",
      "Jeoparty.Games.*",
      "Jeoparty.Parties",
      "Jeoparty.Parties.*"
    ],
    infrastructure: ["Jeoparty.Mailer", "Jeoparty.Repo"],
    runtime: "Jeoparty.Application"
  ],
  deps: [
    forbidden: [
      {:domain, :web}
    ]
  ],
  smells: [
    strict: true
  ]
]
