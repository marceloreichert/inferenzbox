defmodule Mix.Tasks.MuzeroTrain do
  @shortdoc "Treina o agente MuZero em dados sintéticos de PETR4"

  use Mix.Task

  alias Inferenzbox.Muzero.{Config, MarketData, Net, TradingEnv, Zero}

  @impl Mix.Task
  def run(_args) do
    Nx.global_default_backend({EXLA.Backend, client: :host})

    market = MarketData.synthetic(20_000)
    split  = round(market.n * 0.7)

    train_market = %{
      market |
      prices:   Enum.slice(market.prices,   0, split),
      features: Enum.slice(market.features, 0, split),
      n:        split
    }

    env_train = TradingEnv.new(train_market, window: 64)

    cfg = Config.from_env(env_train, latent_dim: 64, hidden: 128, k_unroll: 5, gamma: env_train.gamma)

    args = %{
      num_iterations:          4,
      num_selfplay_iterations: 8,
      num_epochs:              4,
      batch_size:              64,
      temperature:             1.1,
      num_mcts_searches:       40,
      dirichlet_epsilon:       0.25,
      dirichlet_alpha:         0.3,
      action_size:             cfg.action_size,
      k_unroll:                cfg.k_unroll,
      gamma:                   cfg.gamma
    }

    case Process.whereis(Net) do
      nil -> :ok
      pid -> Agent.stop(pid)
    end

    {:ok, _} = Net.start_link(cfg, 0.001)

    Zero.learn(env_train, args)
  end
end
