defmodule JeopartyWeb.PartyLive.Invitation do
  @moduledoc "Shared party join link and QR code."
  use JeopartyWeb, :verified_routes

  @qr_size 200

  def join_url(party) do
    JeopartyWeb.public_url(
      ~p"/party/#{party.code}/join?party_code=#{party.code}",
      url(~p"/party/#{party.code}/join?party_code=#{party.code}")
    )
  end

  def qr_svg(join_url) do
    join_url
    |> QRCodeEx.encode()
    |> QRCodeEx.svg(width: @qr_size)
    |> String.replace(
      "<svg ",
      ~s(<svg viewBox="0 0 #{@qr_size} #{@qr_size}" preserveAspectRatio="xMidYMid meet" ),
      global: false
    )
  end
end
