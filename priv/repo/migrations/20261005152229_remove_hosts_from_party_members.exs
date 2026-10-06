defmodule Jeoparty.Repo.Migrations.RemoveHostsFromPartyMembers do
  use Ecto.Migration

  def change do
    execute """
    DELETE FROM party_members
    WHERE EXISTS (
      SELECT 1 FROM parties
      WHERE parties.id = party_members.party_id
        AND parties.host_id = party_members.user_id
    )
    """
  end
end
