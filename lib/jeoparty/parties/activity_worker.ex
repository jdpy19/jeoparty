defmodule Jeoparty.Parties.ActivityWorker do
  @moduledoc false

  use Oban.Worker, queue: :default, max_attempts: 3

  require Logger

  @impl Oban.Worker
  def perform(%Oban.Job{args: %{"action" => action, "member_id" => member_id}}) do
    Logger.debug("party activity: #{action} for member #{member_id}")
    :ok
  end
end
