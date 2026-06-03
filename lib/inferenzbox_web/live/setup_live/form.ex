defmodule InferenzboxWeb.SetupLive.Form do
  use InferenzboxWeb, :live_view
  alias Inferenzbox.Queries.SetupQuery
  alias Inferenzbox.Schemas.SetupSchema

  def candle_type_label("alta"), do: "Alta"
  def candle_type_label("baixa"), do: "Baixa"
  def candle_type_label("neutro"), do: "Neutro"

  def candle_type_icon("alta"), do: "▲"
  def candle_type_icon("baixa"), do: "▼"
  def candle_type_icon("neutro"), do: "◆"

  def candle_type_active_class("alta"), do: "border-green-500 bg-green-50 text-green-700"
  def candle_type_active_class("baixa"), do: "border-red-500 bg-red-50 text-red-700"
  def candle_type_active_class("neutro"), do: "border-gray-400 bg-gray-100 text-gray-700"

  @impl true
  def mount(params, _session, socket) do
    {setup, action} =
      case params do
        %{"id" => id} -> {SetupQuery.get_setup!(id), :edit}
        _ -> {%SetupSchema{candle_types: []}, :new}
      end

    candles_count = setup.candles_count || 0

    {:ok,
     socket
     |> assign(:action, action)
     |> assign(:setup, setup)
     |> assign(:candles_count, candles_count)
     |> assign(:candle_types, SetupSchema.candle_types())
     |> assign(:form, to_form(SetupQuery.change_setup(setup)))}
  end

  @impl true
  def handle_event("validate", %{"setup_schema" => params}, socket) do
    candles_count = params |> Map.get("candles_count", "0") |> parse_int()
    params = normalize_candle_types(params)

    form =
      socket.assigns.setup
      |> SetupQuery.change_setup(params)
      |> Map.put(:action, :validate)
      |> to_form()

    {:noreply, assign(socket, form: form, candles_count: candles_count)}
  end

  @impl true
  def handle_event("save", %{"setup_schema" => params}, socket) do
    params = normalize_candle_types(params)

    result =
      case socket.assigns.action do
        :new -> SetupQuery.create_setup(params)
        :edit -> SetupQuery.update_setup(socket.assigns.setup, params)
      end

    case result do
      {:ok, setup} ->
        next = if socket.assigns.action == :new, do: ~p"/setups/#{setup.id}/rules", else: ~p"/setups"
        {:noreply, socket |> put_flash(:info, "Setup salvo com sucesso.") |> push_navigate(to: next)}

      {:error, changeset} ->
        {:noreply, assign(socket, form: to_form(changeset))}
    end
  end

  defp normalize_candle_types(%{"candle_types" => types} = params)
       when is_map(types) and map_size(types) > 0 do
    indexed =
      types
      |> Enum.reject(fn {k, _} -> String.starts_with?(k, "_") end)
      |> Map.new(fn {k, v} -> {String.to_integer(k), v} end)

    if map_size(indexed) == 0 do
      Map.put(params, "candle_types", [])
    else
      max_index = indexed |> Map.keys() |> Enum.max()
      sorted = Enum.map(0..max_index, fn i -> Map.get(indexed, i, "") end)
      Map.put(params, "candle_types", sorted)
    end
  end

  defp normalize_candle_types(params), do: params

  defp parse_int(val) when is_binary(val) do
    case Integer.parse(val) do
      {n, _} when n > 0 -> n
      _ -> 0
    end
  end

  defp parse_int(_), do: 0
end
