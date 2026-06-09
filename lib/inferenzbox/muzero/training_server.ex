defmodule Inferenzbox.Muzero.TrainingServer do
  use GenServer

  alias Inferenzbox.Muzero.{Backtest, Config, MarketData, TradingEnv, Zero}

  @net Inferenzbox.Muzero.Net

  @pubsub Inferenzbox.PubSub
  @topic "muzero:training"

  # ── API pública ─────────────────────────────────────────────────────────────

  def start_link(_), do: GenServer.start_link(__MODULE__, initial_state(), name: __MODULE__)

  def state, do: GenServer.call(__MODULE__, :state)

  def start_training(opts \\ []) do
    GenServer.call(__MODULE__, {:start_training, opts})
  end

  def subscribe, do: Phoenix.PubSub.subscribe(@pubsub, @topic)

  # ── callbacks ───────────────────────────────────────────────────────────────

  @impl true
  def init(state), do: {:ok, state}

  @impl true
  def handle_call(:state, _from, state), do: {:reply, state, state}

  @impl true
  def handle_call({:start_training, _opts}, _from, %{status: :training} = state) do
    {:reply, {:error, :already_training}, state}
  end

  @impl true
  def handle_call({:start_training, opts}, _from, state) do
    server = self()
    Task.start(fn -> run_training(server, opts) end)
    new_state = %{state | status: :training, logs: [], backtest: nil, started_at: DateTime.utc_now()}
    broadcast({:status, :training})
    {:reply, :ok, new_state}
  end

  @impl true
  def handle_info({:log, msg}, state) do
    new_state = %{state | logs: state.logs ++ [msg]}
    broadcast({:log, msg})
    {:noreply, new_state}
  end

  @impl true
  def handle_info({:done, :ok, backtest}, state) do
    new_state = %{state | status: :done, backtest: backtest, finished_at: DateTime.utc_now()}
    broadcast({:status, :done})
    broadcast({:backtest, backtest})
    {:noreply, new_state}
  end

  @impl true
  def handle_info({:done, {:error, reason}}, state) do
    msg = "ERRO: #{reason}"
    new_state = %{state | status: :error, logs: state.logs ++ [msg], finished_at: DateTime.utc_now()}
    broadcast({:status, :error})
    broadcast({:log, msg})
    {:noreply, new_state}
  end

  # ── internals ───────────────────────────────────────────────────────────────

  defp initial_state do
    %{status: :idle, logs: [], backtest: nil, started_at: nil, finished_at: nil}
  end

  defp broadcast(payload), do: Phoenix.PubSub.broadcast(@pubsub, @topic, {:muzero, payload})

  defp run_training(server, opts) do
    notify = fn msg -> send(server, {:log, msg}) end

    try do
      Nx.global_default_backend({EXLA.Backend, client: :host})

      n_data     = Keyword.get(opts, :n_data, 20_000)
      window     = Keyword.get(opts, :window, 64)
      target_pct = Keyword.get(opts, :target_pct, 0.03)

      notify.("Gerando dados sintéticos (#{n_data} ticks)…")
      market = MarketData.synthetic(n_data)
      split  = round(market.n * 0.7)

      train_market = %{market |
        prices:   Enum.slice(market.prices,   0, split),
        features: Enum.slice(market.features, 0, split),
        n:        split
      }

      test_market = %{market |
        prices:   Enum.slice(market.prices,   split, market.n - split),
        features: Enum.slice(market.features, split, market.n - split),
        n:        market.n - split
      }

      env_train = TradingEnv.new(train_market, window: window, target_pct: target_pct)
      env_test  = TradingEnv.new(test_market,  window: window, target_pct: target_pct)

      cfg = Config.from_env(env_train, latent_dim: 64, hidden: 128, k_unroll: 5, gamma: env_train.gamma)

      args = %{
        num_iterations:          Keyword.get(opts, :num_iterations, 4),
        num_selfplay_iterations: Keyword.get(opts, :num_selfplay_iterations, 8),
        num_epochs:              Keyword.get(opts, :num_epochs, 4),
        batch_size:              Keyword.get(opts, :batch_size, 64),
        temperature:             1.1,
        num_mcts_searches:       Keyword.get(opts, :num_mcts_searches, 40),
        dirichlet_epsilon:       0.25,
        dirichlet_alpha:         0.3,
        action_size:             cfg.action_size,
        k_unroll:                cfg.k_unroll,
        gamma:                   cfg.gamma
      }

      notify.("Config: #{cfg.latent_dim}d latente | #{args.num_iterations} iter. | meta de vitória: #{target_pct * 100}%")

      case Process.whereis(@net) do
        nil -> :ok
        pid -> Agent.stop(pid)
      end

      {:ok, _} = @net.start_link(cfg, 0.001)
      notify.("Rede neural inicializada.")

      Zero.learn(env_train, args, notify: notify)

      notify.("Treino concluído. Executando backtest no conjunto de teste…")
      backtest = Backtest.run(env_test, args, notify)

      send(server, {:done, :ok, backtest})
    rescue
      e -> send(server, {:done, {:error, Exception.message(e)}})
    end
  end
end
