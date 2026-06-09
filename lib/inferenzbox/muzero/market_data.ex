defmodule Inferenzbox.Muzero.MarketData do
  @doc "Lê um CSV com cabeçalho contendo ao menos a coluna `price`."
  def from_csv(path) do
    [header | rows] =
      path
      |> File.read!()
      |> String.split("\n", trim: true)
      |> Enum.map(&String.split(&1, [",", ";", "\t"], trim: true))

    cols  = header |> Enum.map(&String.downcase/1) |> Enum.with_index() |> Map.new()
    pcol  = Map.fetch!(cols, "price")
    vcol  = Map.get(cols, "volume")

    prices =
      Enum.map(rows, fn r -> r |> Enum.at(pcol) |> parse_float() end)

    volumes =
      if vcol, do: Enum.map(rows, fn r -> r |> Enum.at(vcol) |> parse_float() end), else: nil

    build(prices, volumes)
  end

  @doc "Série sintética mean-reverting + tendência, só para testar a pipeline."
  def synthetic(n \\ 20_000) do
    :rand.seed(:exsss, {1, 2, 3})

    {prices, _} =
      Enum.map_reduce(1..n, 100.0, fn _i, p ->
        drift = 0.00002
        mr    = (100.0 - p) * 0.0008
        shock = :rand.normal() * 0.05
        np    = max(p + drift * p + mr + shock, 1.0)
        {np, np}
      end)

    build(prices, nil)
  end

  defp build(prices, volumes) do
    n = length(prices)
    pl = prices

    log_ret = causal_log_returns(pl)
    mom_s   = rolling_mean(log_ret, 10)
    mom_l   = rolling_mean(log_ret, 60)
    vol_s   = rolling_std(log_ret, 30)
    zprice  = zscore_rolling(pl, 60)

    vol_feat =
      case volumes do
        nil -> List.duplicate(0.0, n)
        v   -> zscore_rolling(v, 60)
      end

    feats =
      [log_ret, mom_s, mom_l, vol_s, zprice, vol_feat]
      |> Enum.zip_with(& &1)

    %{
      prices:     pl,
      features:   feats,
      n:          n,
      n_features: 6
    }
  end

  defp parse_float(s), do: s |> String.trim() |> Float.parse() |> elem(0)

  defp causal_log_returns([_ | _] = p) do
    [first | _] = p
    [0.0 | Enum.zip_with(tl(p), p, fn a, b -> :math.log(a / b) end)]
    |> Enum.take(length(p))
    |> then(fn l -> if length(l) == length(p), do: l, else: [0.0 | l] end)
    |> Enum.take(length(p))
    |> case do
      l when length(l) == length(p) -> l
      _ -> [0.0 | Enum.zip_with(tl(p), p, fn a, b -> :math.log(a / b) end)]
    end
    |> Enum.take(length([first | tl(p)]))
  end

  defp rolling_mean(xs, w) do
    xs
    |> Enum.with_index()
    |> Enum.map(fn {_x, i} ->
      lo  = max(0, i - w + 1)
      win = Enum.slice(xs, lo..i)
      Enum.sum(win) / length(win)
    end)
  end

  defp rolling_std(xs, w) do
    xs
    |> Enum.with_index()
    |> Enum.map(fn {_x, i} ->
      lo  = max(0, i - w + 1)
      win = Enum.slice(xs, lo..i)
      m   = Enum.sum(win) / length(win)
      var = Enum.reduce(win, 0.0, fn x, a -> a + (x - m) * (x - m) end) / length(win)
      :math.sqrt(var)
    end)
  end

  defp zscore_rolling(xs, w) do
    xs
    |> Enum.with_index()
    |> Enum.map(fn {x, i} ->
      lo  = max(0, i - w + 1)
      win = Enum.slice(xs, lo..i)
      m   = Enum.sum(win) / length(win)
      var = Enum.reduce(win, 0.0, fn v, a -> a + (v - m) * (v - m) end) / length(win)
      sd  = :math.sqrt(var)
      if sd > 1.0e-9, do: (x - m) / sd, else: 0.0
    end)
  end
end
