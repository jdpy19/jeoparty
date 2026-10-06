defmodule JeopartyWeb.DataDisplay do
  @moduledoc "Stateless components for presenting structured application data."
  use Phoenix.Component

  attr :id, :string, default: nil
  attr :variant, :string, default: "default", values: ~w(default elevated outlined muted)
  attr :class, :any, default: nil
  attr :rest, :global
  slot :header
  slot :inner_block, required: true
  slot :footer

  def card(%{variant: variant} = assigns) do
    assigns = assign(assigns, :variant_class, card_variant(variant))

    ~H"""
    <article id={@id} class={["overflow-hidden rounded-2xl", @variant_class, @class]} {@rest}>
      <header :if={@header != []} class="border-b border-base-content/10 px-5 py-4 sm:px-6">
        {render_slot(@header)}
      </header>
      <div class="p-5 sm:p-6">{render_slot(@inner_block)}</div>
      <footer :if={@footer != []} class="border-t border-base-content/10 px-5 py-4 sm:px-6">
        {render_slot(@footer)}
      </footer>
    </article>
    """
  end

  defp card_variant("default"), do: "border border-base-300 bg-base-100"
  defp card_variant("elevated"), do: "border border-base-300 bg-base-100 shadow-xl shadow-black/5"
  defp card_variant("outlined"), do: "border-2 border-primary/25 bg-transparent"
  defp card_variant("muted"), do: "border border-base-300/70 bg-base-200/60"

  attr :id, :string, default: nil
  attr :variant, :string, default: "neutral", values: ~w(neutral primary success warning danger)
  attr :size, :string, default: "md", values: ~w(sm md lg)
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true

  def badge(%{variant: variant, size: size} = assigns) do
    assigns =
      assigns
      |> assign(:variant_class, badge_variant(variant))
      |> assign(:size_class, badge_size(size))

    ~H"""
    <span
      id={@id}
      class={[
        "inline-flex items-center rounded-full font-bold leading-none",
        @variant_class,
        @size_class,
        @class
      ]}
      {@rest}
    >
      {render_slot(@inner_block)}
    </span>
    """
  end

  defp badge_variant("neutral"), do: "bg-base-200 text-base-content/70"
  defp badge_variant("primary"), do: "bg-primary/15 text-primary"
  defp badge_variant("success"), do: "bg-success/15 text-success"
  defp badge_variant("warning"), do: "bg-warning/20 text-warning-content"
  defp badge_variant("danger"), do: "bg-error/15 text-error"

  defp badge_size("sm"), do: "px-2 py-1 text-[0.65rem]"
  defp badge_size("md"), do: "px-2.5 py-1.5 text-xs"
  defp badge_size("lg"), do: "px-3 py-2 text-sm"

  attr :id, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global
  slot :inner_block, required: true
  slot :subtitle
  slot :actions

  def header(assigns) do
    ~H"""
    <header
      id={@id}
      class={["pb-4", @actions != [] && "flex items-center justify-between gap-6", @class]}
      {@rest}
    >
      <div>
        <h1 class="text-lg font-semibold leading-8">{render_slot(@inner_block)}</h1>
        <p :if={@subtitle != []} class="text-sm text-base-content/70">{render_slot(@subtitle)}</p>
      </div>
      <div :if={@actions != []} class="flex-none">{render_slot(@actions)}</div>
    </header>
    """
  end

  attr :id, :string, required: true
  attr :rows, :any, required: true
  attr :row_id, :any, default: nil
  attr :row_click, :any, default: nil
  attr :row_item, :any, default: &Function.identity/1
  attr :class, :any, default: nil
  attr :rest, :global

  slot :col, required: true do
    attr :label, :string
  end

  slot :action

  def table(assigns) do
    assigns =
      with %{rows: %Phoenix.LiveView.LiveStream{}} <- assigns do
        assign(assigns, row_id: assigns.row_id || fn {id, _item} -> id end)
      end

    ~H"""
    <div class="overflow-x-auto">
      <table id={@id} class={["w-full border-collapse text-left text-sm", @class]} {@rest}>
        <thead class="border-b border-base-300 text-xs uppercase tracking-wider text-base-content/55">
          <tr>
            <th :for={col <- @col} class="px-4 py-3">{col[:label]}</th>
            <th :if={@action != []} class="px-4 py-3"><span class="sr-only">Actions</span></th>
          </tr>
        </thead>
        <tbody
          id={"#{@id}-rows"}
          phx-update={is_struct(@rows, Phoenix.LiveView.LiveStream) && "stream"}
        >
          <tr
            :for={row <- @rows}
            id={@row_id && @row_id.(row)}
            class="border-b border-base-300/70 last:border-0"
          >
            <td
              :for={col <- @col}
              phx-click={@row_click && @row_click.(row)}
              class={["px-4 py-3", @row_click && "cursor-pointer"]}
            >
              {render_slot(col, @row_item.(row))}
            </td>
            <td :if={@action != []} class="w-0 px-4 py-3 font-semibold">
              <div class="flex gap-4">
                <%= for action <- @action do %>
                  {render_slot(action, @row_item.(row))}
                <% end %>
              </div>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  attr :id, :string, default: nil
  attr :class, :any, default: nil
  attr :rest, :global

  slot :item, required: true do
    attr :title, :string, required: true
  end

  def list(assigns) do
    ~H"""
    <ul id={@id} class={["divide-y divide-base-300", @class]} {@rest}>
      <li :for={item <- @item} class="py-3 first:pt-0 last:pb-0">
        <p class="font-bold">{item.title}</p>
        <div class="mt-1 text-sm text-base-content/70">{render_slot(item)}</div>
      </li>
    </ul>
    """
  end
end
