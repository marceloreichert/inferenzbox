defmodule Inferenzbox.Scanner do
  alias Inferenzbox.Queries.{SetupQuery, SetupRuleQuery, TickerQuery}

  @doc """
  Slides a window of `setup.candles_count` candles over the stock's ticker history
  and returns every sequence that satisfies all candle_types and setup_rules.
  """
  def scan(stock_id, setup_id) do
    setup = SetupQuery.get_setup!(setup_id)
    rules = SetupRuleQuery.list_by_setup(setup_id)
    n = setup.candles_count
    tickers = TickerQuery.list_by_stock(stock_id, limit: 5000)

    if length(tickers) < n do
      {:ok, []}
    else
      matches =
        tickers
        |> Enum.chunk_every(n, 1, :discard)
        |> Enum.filter(&window_matches?(&1, setup.candle_types, rules))
        |> Enum.map(fn window ->
          %{date: List.last(window).date, candles: window}
        end)

      {:ok, matches}
    end
  rescue
    e -> {:error, Exception.message(e)}
  end

  defp window_matches?(window, candle_types, rules) do
    types_ok?(window, candle_types) and rules_ok?(window, rules)
  end

  defp types_ok?(window, candle_types) do
    window
    |> Enum.zip(candle_types)
    |> Enum.all?(fn {candle, type} -> type_match?(candle, type) end)
  end

  defp type_match?(c, "alta"),    do: c.close > c.open
  defp type_match?(c, "baixa"),   do: c.close < c.open
  defp type_match?(_c, "neutro"), do: true
  defp type_match?(_c, _),        do: true

  defp rules_ok?(window, rules) do
    Enum.all?(rules, &rule_match?(window, &1))
  end

  defp rule_match?(window, rule) do
    val1 = get_val(Enum.at(window, rule.posicao1 - 1), rule.candle1)
    val2 = get_val(Enum.at(window, rule.posicao2 - 1), rule.candle2)

    if is_nil(val1) or is_nil(val2) or val2 == 0.0 do
      false
    else
      pct = (rule.percentage || 0) / 100.0
      ref = val2 * (1.0 + pct)

      case rule.operator do
        "gt" -> val1 > ref
        "lt" -> val1 < ref
        "eq" -> abs(val1 - ref) / abs(val2) < 0.005
        _    -> false
      end
    end
  end

  defp get_val(nil, _),      do: nil
  defp get_val(c, "open"),   do: c.open
  defp get_val(c, "high"),   do: c.high
  defp get_val(c, "low"),    do: c.low
  defp get_val(c, "close"),  do: c.close
end
