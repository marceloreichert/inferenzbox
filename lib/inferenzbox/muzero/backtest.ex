defmodule Inferenzbox.Muzero.Backtest do
  @moduledoc """
  Avalia o agente treinado no conjunto de teste.

  Vitória por trade: preço de saída ≥ entry_price × (1 + target_pct + 2×cost).
  """

  alias Inferenzbox.Muzero.{MCTS, TradingEnv, Utils}

  @doc """
  Roda o agente no `env` de teste e retorna métricas agregadas.

  Retorna:
    %{
      total_return:    float,   # retorno líquido acumulado
      buy_and_hold:    float,   # retorno passivo (comprar e segurar)
      n_trades:        int,     # número de trades (entradas)
      n_victories:     int,     # trades vitoriosos (atingiram target_pct)
      win_rate:        float,   # n_victories / n_trades (0.0..1.0)
      victory:         bool,    # agente supera buy-and-hold E win_rate > 0
      target_pct:      float,
    }
  """
  def run(env, args, notify \\ &IO.puts/1) do
    notify.("Iniciando backtest…")

    start = env.start_min
    state = TradingEnv.initial_state(env, start)

    {final_state, trades, cumulative_reward} = episode(env, args, state, [], 0.0)

    n_trades    = length(trades)
    n_victories = Enum.count(trades, & &1.victory)
    win_rate    = if n_trades > 0, do: n_victories / n_trades, else: 0.0

    first_price = Enum.at(env.prices_list, start)
    last_price  = Enum.at(env.prices_list, final_state.idx)
    buy_and_hold = (last_price - first_price) / first_price

    result = %{
      total_return: cumulative_reward,
      buy_and_hold: buy_and_hold,
      n_trades:     n_trades,
      n_victories:  n_victories,
      win_rate:     win_rate,
      victory:      cumulative_reward > buy_and_hold and win_rate > 0,
      target_pct:   env.target_pct
    }

    notify.("Backtest concluído: retorno=#{pct(result.total_return)} | B&H=#{pct(buy_and_hold)} | trades=#{n_trades} | vitórias=#{n_victories} (#{pct(win_rate)})")

    result
  end

  # ── loop do episódio ────────────────────────────────────────────────────────

  defp episode(env, args, state, trades, acc_reward) do
    obs   = TradingEnv.encode(env, state) |> Nx.reshape({1, env.n_channels, 1, env.window})
    valid = TradingEnv.valid_actions(env, state)

    probs  = MCTS.search(obs, valid, args)
    action = probs |> Utils.apply_temperature(0.1) |> Utils.mask_and_normalize(valid) |> Utils.sample_action(env.action_size)

    prev_pos     = state.position
    prev_entry   = state.entry_price
    {next, reward, done?} = TradingEnv.step(env, state, action)

    # Registra o trade quando saímos de uma posição longa
    trades =
      if prev_pos == 1 and next.position == 0 do
        exit_price = Enum.at(env.prices_list, next.idx)
        v = TradingEnv.victory?(env, exit_price, prev_entry)
        gain = if prev_entry, do: (exit_price - prev_entry) / prev_entry, else: 0.0
        [%{victory: v, gain: gain, entry: prev_entry, exit: exit_price} | trades]
      else
        trades
      end

    if done? do
      {next, Enum.reverse(trades), acc_reward + reward}
    else
      episode(env, args, next, trades, acc_reward + reward)
    end
  end

  defp pct(f), do: "#{Float.round(f * 100, 2)}%"
end
