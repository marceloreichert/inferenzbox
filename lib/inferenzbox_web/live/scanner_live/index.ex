defmodule InferenzboxWeb.ScannerLive.Index do
  use InferenzboxWeb, :live_view

  alias Inferenzbox.Queries.{StockQuery, SetupQuery}
  alias Inferenzbox.Scanner

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       stocks: StockQuery.list(),
       setups: SetupQuery.list_setups(),
       selected_stock: nil,
       selected_setup: nil,
       matches: [],
       loading: false,
       error: nil,
       scanned: false
     )}
  end

  @impl true
  def handle_event("scan", %{"stock_id" => stock_id, "setup_id" => setup_id}, socket)
      when stock_id != "" and setup_id != "" do
    setup = SetupQuery.get_setup!(setup_id)
    stock = Enum.find(socket.assigns.stocks, &(&1.id == stock_id))

    socket =
      assign(socket,
        loading: true,
        error: nil,
        matches: [],
        scanned: false,
        selected_stock: stock,
        selected_setup: setup
      )

    send(self(), {:do_scan, stock_id, setup_id})
    {:noreply, socket}
  end

  def handle_event("scan", _params, socket) do
    {:noreply, assign(socket, error: "Selecione uma ação e um setup.")}
  end

  @impl true
  def handle_info({:do_scan, stock_id, setup_id}, socket) do
    case Scanner.scan(stock_id, setup_id) do
      {:ok, matches} ->
        {:noreply,
         assign(socket,
           matches: Enum.reverse(matches),
           loading: false,
           scanned: true,
           error: nil
         )}

      {:error, msg} ->
        {:noreply, assign(socket, error: msg, loading: false, scanned: true)}
    end
  end

  def format_price(nil), do: "-"
  def format_price(v) when is_float(v), do: :erlang.float_to_binary(v, decimals: 2)
  def format_price(v), do: to_string(v)

  def candle_class(candle) do
    if candle.close >= candle.open, do: "text-green-700", else: "text-red-700"
  end

  def candle_symbol(candle) do
    if candle.close >= candle.open, do: "▲", else: "▼"
  end
end
