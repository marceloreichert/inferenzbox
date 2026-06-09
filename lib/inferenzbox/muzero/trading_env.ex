defmodule Inferenzbox.Muzero.TradingEnv do
  @moduledoc """
  Ambiente single-agent (MDP). Ações: 0 = Hold, 1 = Buy (long), 2 = Sell (flat).

  Um trade é **vitorioso** quando o preço sobe `target_pct` (padrão 3%) acima
  do preço de compra, descontados os custos de entrada e saída.
  """

  defstruct [
    :feat_t,
    :prices_list,
    :n_features,
    :n_channels,
    :window,
    :action_size,
    :cost,
    :target_pct,
    :gamma,
    :max_steps,
    :start_min,
    :end_idx
  ]

  def new(market, opts \\ []) do
    window = Keyword.get(opts, :window, 64)
    feat_t = market.features |> Nx.tensor(type: :f32)

    %Inferenzbox.Muzero.TradingEnv{
      feat_t:      feat_t,
      prices_list: market.prices,
      n_features:  market.n_features,
      n_channels:  market.n_features + 1,
      window:      window,
      action_size: 3,
      cost:        Keyword.get(opts, :cost, 0.0005),
      target_pct:  Keyword.get(opts, :target_pct, 0.03),
      gamma:       Keyword.get(opts, :gamma, 0.997),
      max_steps:   Keyword.get(opts, :max_steps, 256),
      start_min:   window - 1,
      end_idx:     market.n - 1
    }
  end

  # Estado inclui entry_price para rastrear preço de entrada do trade atual
  def initial_state(%Inferenzbox.Muzero.TradingEnv{} = env, start_idx) do
    %{idx: max(start_idx, env.start_min), position: 0, t: 0, entry_price: nil}
  end

  def valid_actions(_env, %{position: 0}), do: [1, 1, 0]
  def valid_actions(_env, %{position: 1}), do: [1, 0, 1]

  def step(%Inferenzbox.Muzero.TradingEnv{} = env, %{idx: i} = state, action) do
    old_pos = state.position
    new_pos = apply_action(old_pos, action)

    p_now  = Enum.at(env.prices_list, i)
    p_next = Enum.at(env.prices_list, i + 1)
    ret    = (p_next - p_now) / p_now

    pnl    = new_pos * ret
    cost   = env.cost * abs(new_pos - old_pos)
    reward = pnl - cost

    # Rastreia preço de entrada: grava quando compra, limpa quando vende
    entry_price =
      cond do
        old_pos == 0 and new_pos == 1 -> p_now   # entrada
        new_pos == 0                  -> nil      # saída
        true                          -> state.entry_price
      end

    next  = %{state | idx: i + 1, position: new_pos, t: state.t + 1, entry_price: entry_price}
    done? = i + 1 >= env.end_idx or state.t + 1 >= env.max_steps

    {next, reward, done?}
  end

  @doc """
  Retorna true se o trade foi vitorioso: preço de saída subiu ≥ `target_pct`
  acima do preço de entrada, descontados os custos de entrada + saída.
  """
  def victory?(%Inferenzbox.Muzero.TradingEnv{} = env, exit_price, entry_price)
      when is_number(entry_price) and entry_price > 0 do
    net_gain = (exit_price - entry_price) / entry_price - 2 * env.cost
    net_gain >= env.target_pct
  end

  def victory?(_env, _exit_price, nil), do: false

  defp apply_action(pos, 0), do: pos
  defp apply_action(_pos, 1), do: 1
  defp apply_action(_pos, 2), do: 0

  def terminal?(%Inferenzbox.Muzero.TradingEnv{} = env, %{idx: i, t: t}) do
    i + 1 >= env.end_idx or t >= env.max_steps
  end

  def encode(%Inferenzbox.Muzero.TradingEnv{} = env, %{idx: i, position: pos}) do
    w  = env.window
    lo = i - w + 1

    feat =
      env.feat_t[lo..i]
      |> Nx.transpose()

    pos_plane = Nx.broadcast(Nx.tensor(pos * 1.0, type: :f32), {1, w})

    Nx.concatenate([feat, pos_plane], axis: 0)
  end
end
