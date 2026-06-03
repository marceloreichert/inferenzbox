defmodule Inferenzbox.Miner.Events.B3StockEvent do
  require Logger

  @behaviour Inferenzbox.Miner.Behaviours.EventBehaviour

  alias Inferenzbox.Queries.StockQuery

  @base_url "https://brapi.dev/api"
  @interval_ms 1_000 * 60 * 60 * 6

  @spec init(any) :: {:ok, any}
  def init(init_arg), do: {:ok, init_arg}

  @spec interval_ms :: integer()
  def interval_ms(), do: @interval_ms

  @spec process_event :: :ok
  def process_event() do
    now = DateTime.now!("America/Sao_Paulo") |> DateTime.to_string()
    Logger.info("Start Processing B3StockEvent - #{now}")
    do_process()
    Logger.info("End Processing B3StockEvent - #{now}")
  end

  # ── API pública ───────────────────────────────────────────────────────────

  @doc """
  Busca todas as ações da B3 e grava na tabela `stocks`.
  Filtra apenas ações ordinárias/preferenciais, excluindo FIIs, BDRs e ETFs.
  """
  @spec sync_all_stocks() :: {:ok, integer()} | {:error, String.t()}
  def sync_all_stocks do
    case Req.get("#{@base_url}/quote/list") do
      {:ok, %{status: 200, body: %{"stocks" => raw}}} ->
        stocks =
          raw
          |> Enum.filter(&stock?/1)
          |> Enum.map(&parse_stock/1)

        {count, _} = StockQuery.upsert_all(stocks)
        Logger.info("B3StockEvent: #{count} ações gravadas/atualizadas")
        {:ok, count}

      {:ok, %{status: status}} ->
        {:error, "Erro HTTP #{status}"}

      {:error, reason} ->
        {:error, "Falha na conexão: #{inspect(reason)}"}
    end
  end

  # ── Processamento periódico ───────────────────────────────────────────────

  defp do_process, do: sync_all_stocks()

  # ── Classificação ─────────────────────────────────────────────────────────

  # Considera ação apenas símbolos com 4 letras + sufixo 3, 4, 5, 6 ou "UNT"
  defp stock?(%{"stock" => symbol}) when is_binary(symbol) do
    base = String.upcase(symbol)
    Regex.match?(~r/^[A-Z]{4}(3|4|5|6|UNT)$/, base)
  end

  defp stock?(_), do: false

  defp parse_stock(s) do
    symbol = String.upcase(s["stock"] || "")
    %{
      symbol:     symbol,
      name:       s["name"] || s["longName"] || s["shortName"],
      sector:     s["sector"],
      logo_url:   s["logo"] || s["logourl"],
      share_type: detect_share_type(symbol),
      last_price: to_float(s["close"] || s["regularMarketPrice"]),
      change_pct: to_float(s["change"] || s["regularMarketChangePercent"]),
      volume:     to_integer(s["volume"] || s["regularMarketVolume"]),
      market_cap: to_float(s["market_cap"] || s["marketCap"])
    }
  end

  defp detect_share_type(symbol) do
    cond do
      String.ends_with?(symbol, "3")   -> "ON"
      String.ends_with?(symbol, "4")   -> "PN"
      String.ends_with?(symbol, "5")   -> "PNA"
      String.ends_with?(symbol, "6")   -> "PNB"
      String.ends_with?(symbol, "UNT") -> "UNT"
      true                             -> "ON"
    end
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
