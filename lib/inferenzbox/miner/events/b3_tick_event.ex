defmodule Inferenzbox.Miner.Events.B3TickEvent do
  require Logger

  @behaviour Inferenzbox.Miner.Behaviours.EventBehaviour

  alias Inferenzbox.Queries.{StockQuery, TickerQuery, TickDataQuery}

  @yahoo_url "https://query1.finance.yahoo.com/v8/finance/chart"
  @yahoo_headers [{"user-agent", "Mozilla/5.0"}]
  @interval_ms 1_000 * 60 * 60
  @request_delay_ms 100

  @spec init(any) :: {:ok, any}
  def init(init_arg), do: {:ok, init_arg}

  @spec interval_ms :: integer()
  def interval_ms(), do: @interval_ms

  @spec process_event :: :ok
  def process_event() do
    now = DateTime.now!("America/Sao_Paulo") |> DateTime.to_string()
    Logger.info("Start Processing B3TickEvent - #{now}")
    do_process()
    Logger.info("End Processing B3TickEvent - #{now}")
  end

  # ── API pública ───────────────────────────────────────────────────────────

  @doc """
  Busca cotação completa de todos os stocks cadastrados e grava em `tickers`.
  Faz uma chamada por ticker com delay de #{@request_delay_ms}ms entre requests.
  """
  @spec sync_all_quotes() :: {:ok, integer()} | {:error, String.t()}
  def sync_all_quotes do
    stocks = StockQuery.list()

    if stocks == [] do
      Logger.warning("B3TickEvent: nenhum stock cadastrado. Execute B3StockEvent primeiro.")
      {:ok, 0}
    else
      {total, errors} =
        Enum.reduce(stocks, {0, []}, fn stock, {acc_count, acc_errors} ->
          Process.sleep(@request_delay_ms)

          case fetch_quote(stock.symbol) do
            {:ok, result} ->
              row = parse_quote(result, stock.id)
              {count, _} = TickerQuery.upsert_all([row])
              {acc_count + count, acc_errors}

            {:error, msg} ->
              Logger.warning("B3TickEvent: falha em #{stock.symbol} — #{msg}")
              {acc_count, [msg | acc_errors]}
          end
        end)

      Logger.info("B3TickEvent: #{total} cotações gravadas/atualizadas (#{length(errors)} erros)")
      {:ok, total}
    end
  end

  @doc """
  Busca candles históricos de um papel.

  range: 1d | 5d | 1mo | 3mo | 6mo | 1y | 2y | 5y | max
  interval: 1m | 5m | 15m | 1h | 1d | 1wk | 1mo
  """
  @spec fetch_candles(String.t(), String.t(), String.t()) :: {:ok, map()} | {:error, String.t()}
  def fetch_candles(ticker, range \\ "max", interval \\ "1d") do
    symbol = "#{String.upcase(ticker)}.SA"
    url = "#{@yahoo_url}/#{symbol}"

    case Req.get(url, params: [range: range, interval: interval], headers: @yahoo_headers) do
      {:ok, %{status: 200, body: body}} -> parse_candle_response(body, ticker)
      {:ok, %{status: 404}} -> {:error, "Papel não encontrado: #{ticker}"}
      {:ok, %{status: status}} -> {:error, "Erro HTTP #{status}"}
      {:error, reason} -> {:error, inspect(reason)}
    end
  end

  defp parse_candle_response(body, ticker) do
    case get_in(body, ["chart", "result"]) do
      [result | _] ->
        meta = result["meta"]
        timestamps = result["timestamp"] || []
        quotes = get_in(result, ["indicators", "quote", Access.at(0)]) || %{}

        candles =
          timestamps
          |> Enum.with_index()
          |> Enum.map(fn {ts, i} ->
            %{
              date: format_date(ts),
              open: Enum.at(quotes["open"] || [], i),
              high: Enum.at(quotes["high"] || [], i),
              low: Enum.at(quotes["low"] || [], i),
              close: Enum.at(quotes["close"] || [], i),
              volume: Enum.at(quotes["volume"] || [], i) || 0
            }
          end)
          |> Enum.reject(&(is_nil(&1.open) or is_nil(&1.close)))

        prev = to_float(meta["chartPreviousClose"])
        price = to_float(meta["regularMarketPrice"])

        change_pct =
          if price && prev && prev > 0, do: Float.round((price - prev) / prev * 100, 2), else: nil

        {:ok,
         %{
           ticker: ticker,
           name: meta["longName"] || meta["shortName"] || ticker,
           candles: candles,
           current_price: price,
           change_pct: change_pct
         }}

      _ ->
        {:error, "Resposta inválida para #{ticker}"}
    end
  end

  defp format_date(unix) when is_integer(unix) do
    unix |> DateTime.from_unix!() |> DateTime.to_date() |> Date.to_string()
  end

  defp format_date(other), do: to_string(other)

  @doc """
  Busca e grava candles diários de todos os stocks.
  Para cada stock busca apenas os dias posteriores ao último já gravado.
  """
  @spec sync_daily_candles(String.t(), keyword()) :: {:ok, integer()} | {:error, String.t()}
  def sync_daily_candles(range \\ "max", opts \\ []) do
    stocks = StockQuery.list(opts)

    if stocks == [] do
      Logger.warning("B3TickEvent: nenhum stock. Execute B3StockEvent primeiro.")
      {:ok, 0}
    else
      total =
        Enum.reduce(stocks, 0, fn stock, acc ->
          Process.sleep(@request_delay_ms)

          case fetch_candles(stock.symbol, range, "1d") do
            {:ok, %{candles: candles}} ->
              last = TickerQuery.last_date(stock.id)

              new_candles =
                candles
                |> Enum.filter(fn c ->
                  is_nil(last) or c.date > Date.to_string(last)
                end)
                |> Enum.map(fn c ->
                  %{
                    stock_id: stock.id,
                    date: Date.from_iso8601!(c.date),
                    open: round_price(c.open),
                    high: round_price(c.high),
                    low: round_price(c.low),
                    close: round_price(c.close),
                    volume: c.volume
                  }
                end)

              if new_candles != [] do
                {count, _} = TickerQuery.upsert_all(new_candles)
                acc + count
              else
                acc
              end

            {:error, msg} ->
              Logger.warning("B3TickEvent candles: falha em #{stock.symbol} — #{msg}")
              acc
          end
        end)

      Logger.info("B3TickEvent: #{total} candles diários gravados")
      {:ok, total}
    end
  end

  @doc """
  Busca candles intraday de um papel e grava em `tick_data`.

  symbol: símbolo sem sufixo .SA (ex: "PETR4")
  range: 1d | 5d | 7d  (Yahoo limita 1m a 7 dias)
  interval: 1m | 5m | 15m | 30m | 1h
  """
  @spec sync_intraday_ticks(String.t(), String.t(), String.t()) ::
          {:ok, integer()} | {:error, String.t()}
  def sync_intraday_ticks(symbol, range \\ "7d", interval \\ "1m") do
    stocks = StockQuery.list(search: symbol)

    case stocks do
      [] ->
        Logger.warning("B3TickEvent: stock #{symbol} não encontrado.")
        {:ok, 0}

      [stock | _] ->
        case fetch_candles(symbol, range, interval) do
          {:ok, %{candles: candles}} ->
            last_ts = TickDataQuery.last_timestamp(stock.id, interval)

            new_ticks =
              candles
              |> Enum.filter(fn c ->
                ts = parse_naive_datetime(c.date)
                is_nil(last_ts) or NaiveDateTime.compare(ts, last_ts) == :gt
              end)
              |> Enum.map(fn c ->
                %{
                  stock_id:  stock.id,
                  timestamp: parse_naive_datetime(c.date),
                  interval:  interval,
                  open:      round_price(c.open),
                  high:      round_price(c.high),
                  low:       round_price(c.low),
                  close:     round_price(c.close),
                  volume:    c.volume
                }
              end)

            if new_ticks != [] do
              {count, _} = TickDataQuery.upsert_all(new_ticks)
              Logger.info("B3TickEvent: #{count} ticks intraday (#{interval}) gravados para #{symbol}")
              {:ok, count}
            else
              Logger.info("B3TickEvent: nenhum tick novo para #{symbol} (#{interval})")
              {:ok, 0}
            end

          {:error, msg} ->
            Logger.warning("B3TickEvent intraday: falha em #{symbol} — #{msg}")
            {:error, msg}
        end
    end
  end

  defp parse_naive_datetime(value) when is_integer(value) do
    value
    |> DateTime.from_unix!()
    |> DateTime.shift_zone!("America/Sao_Paulo")
    |> DateTime.to_naive()
    |> NaiveDateTime.truncate(:second)
  end

  defp parse_naive_datetime(iso) when is_binary(iso) do
    case NaiveDateTime.from_iso8601(iso) do
      {:ok, dt} -> dt
      _ -> Date.from_iso8601!(iso) |> NaiveDateTime.new!(~T[00:00:00])
    end
  end

  defp round_price(nil), do: nil
  defp round_price(v), do: Float.round(v * 1.0, 2)

  # ── Processamento periódico ───────────────────────────────────────────────

  defp do_process do
    sync_daily_candles("max", search: "PETR")
    sync_intraday_ticks("PETR4", "7d", "1m")
  end

  # ── HTTP (Yahoo Finance — sem autenticação) ───────────────────────────────

  defp fetch_quote(symbol) do
    ticker = "#{String.upcase(symbol)}.SA"
    url = "#{@yahoo_url}/#{ticker}"

    case Req.get(url, params: [interval: "1d", range: "max"], headers: @yahoo_headers) do
      {:ok, %{status: 200, body: body}} ->
        case get_in(body, ["chart", "result"]) do
          [result | _] -> {:ok, result["meta"]}
          _ -> {:error, "sem resultado para #{symbol}"}
        end

      {:ok, %{status: 404}} ->
        {:error, "não encontrado"}

      {:ok, %{status: s}} ->
        {:error, "HTTP #{s}"}

      {:error, reason} ->
        {:error, inspect(reason)}
    end
  end

  # ── Parse ─────────────────────────────────────────────────────────────────

  defp parse_quote(meta, stock_id) do
    prev = to_float(meta["chartPreviousClose"])
    price = to_float(meta["regularMarketPrice"])

    change = if price && prev, do: Float.round(price - prev, 4), else: nil

    change_pct =
      if price && prev && prev > 0, do: Float.round((price - prev) / prev * 100, 4), else: nil

    %{
      stock_id: stock_id,
      price: price,
      change: change,
      change_pct: change_pct,
      open: to_float(meta["regularMarketOpen"]),
      high: to_float(meta["regularMarketDayHigh"]),
      low: to_float(meta["regularMarketDayLow"]),
      previous_close: prev,
      volume: to_integer(meta["regularMarketVolume"]),
      market_cap: nil,
      price_earnings: nil,
      earnings_per_share: nil,
      week_52_high: to_float(meta["fiftyTwoWeekHigh"]),
      week_52_low: to_float(meta["fiftyTwoWeekLow"])
    }
  end

  defp to_float(nil), do: nil
  defp to_float(v) when is_float(v), do: v
  defp to_float(v) when is_integer(v), do: v * 1.0

  defp to_float(v) when is_binary(v) do
    case Float.parse(v) do
      {f, _} -> f
      :error -> nil
    end
  end

  defp to_integer(nil), do: nil
  defp to_integer(v) when is_integer(v), do: v
  defp to_integer(v) when is_float(v), do: trunc(v)

  defp to_integer(v) when is_binary(v) do
    case Integer.parse(v) do
      {i, _} -> i
      :error -> nil
    end
  end
end
