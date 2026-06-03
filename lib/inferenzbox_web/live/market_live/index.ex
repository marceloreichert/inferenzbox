defmodule InferenzboxWeb.MarketLive.Index do
  use InferenzboxWeb, :live_view

  alias Inferenzbox.Miner.Events.B3TickEvent

  @ranges [{"1 semana", "5d"}, {"1 mês", "1mo"}, {"3 meses", "3mo"}, {"6 meses", "6mo"}, {"1 ano", "1y"}]
  @intervals [{"Diário", "1d"}, {"Semanal", "1wk"}, {"Mensal", "1mo"}]

  def ranges, do: @ranges
  def intervals, do: @intervals

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       ticker: "",
       range: "3mo",
       interval: "1d",
       result: nil,
       loading: false,
       error: nil,
       chart_spec: "{}"
     )}
  end

  @impl true
  def handle_event("search", %{"ticker" => ticker, "range" => range, "interval" => interval}, socket) do
    ticker = String.trim(ticker)

    if ticker == "" do
      {:noreply, assign(socket, error: "Informe um ticker.", result: nil)}
    else
      socket = assign(socket, loading: true, error: nil, ticker: ticker, range: range, interval: interval)
      send(self(), {:fetch, ticker, range, interval})
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:fetch, ticker, range, interval}, socket) do
    case B3TickEvent.fetch_candles(ticker, range, interval) do
      {:ok, data} ->
        spec = build_ohlcv_spec(data.candles)
        {:noreply, assign(socket, result: data, chart_spec: spec, loading: false, error: nil)}

      {:error, msg} ->
        {:noreply, assign(socket, error: msg, result: nil, loading: false)}
    end
  end

  def format_price(nil), do: "-"
  def format_price(v), do: "R$ #{:erlang.float_to_binary(v * 1.0, decimals: 2)}"

  def format_volume(nil), do: "-"
  def format_volume(v) when v >= 1_000_000, do: "#{Float.round(v / 1_000_000, 1)}M"
  def format_volume(v) when v >= 1_000, do: "#{Float.round(v / 1_000, 1)}K"
  def format_volume(v), do: to_string(v)

  defp build_ohlcv_spec([]), do: "{}"

  defp build_ohlcv_spec(candles) do
    data =
      Enum.map(candles, fn c ->
        color = if c.close >= c.open, do: "#22c55e", else: "#ef4444"
        Map.put(c, :color, color)
      end)

    wick = %{
      mark: %{type: "rule", strokeWidth: 1},
      encoding: %{
        x: %{field: "date", type: "ordinal", axis: %{labelAngle: -45, labelFontSize: 9, tickMinStep: 5}},
        y: %{field: "low", type: "quantitative", scale: %{zero: false}, axis: %{title: "Preço (R$)"}},
        y2: %{field: "high"},
        color: %{field: "color", type: "nominal", scale: nil, legend: nil}
      }
    }

    body = %{
      mark: %{type: "bar", width: %{band: 0.7}},
      encoding: %{
        x: %{field: "date", type: "ordinal"},
        y: %{field: "open", type: "quantitative", scale: %{zero: false}},
        y2: %{field: "close"},
        color: %{field: "color", type: "nominal", scale: nil, legend: nil}
      }
    }

    %{
      "$schema": "https://vega.github.io/schema/vega-lite/v5.json",
      width: "container",
      height: 300,
      background: nil,
      padding: %{top: 10, bottom: 10, left: 10, right: 10},
      config: %{view: %{stroke: nil}},
      data: %{values: data},
      layer: [wick, body]
    }
    |> Jason.encode!()
  end
end
