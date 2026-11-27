# Jeoparty

To start your Phoenix server:

* Run `mix setup` to install and setup dependencies
* Copy `.env.example` to `.env` and fill in any optional credentials.
* Start Phoenix with `mix phx.server`. Development loads `.env` automatically.

Now you can visit [`localhost:4000`](http://localhost:4000) from your browser.

To enable deck generation from proposed categories, set `OPENAI_API_KEY` in `.env`
and optionally choose the Responses API model with `OPENAI_MODEL` (defaults to
`gpt-5-mini`). Restart Phoenix after changing these variables.

Ready to run in production? Please [check our deployment guides](https://phoenix.hexdocs.pm/deployment.html).

## Learn more

* Official website: https://www.phoenixframework.org/
* Guides: https://phoenix.hexdocs.pm/overview.html
* Docs: https://phoenix.hexdocs.pm
* Forum: https://elixirforum.com/c/phoenix-forum
* Source: https://github.com/phoenixframework/phoenix
