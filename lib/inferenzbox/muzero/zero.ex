defmodule Inferenzbox.Muzero.Zero do
  alias Inferenzbox.Muzero.{Net, MCTS, TradingEnv, Utils}

  def learn(env, args, opts \\ []) do
    notify = Keyword.get(opts, :notify, &IO.puts/1)

    Enum.each(1..args.num_iterations, fn it ->
      notify.("iteração #{it}/#{args.num_iterations}")

      trajectories =
        Enum.map(1..args.num_selfplay_iterations, fn i ->
          notify.("  self-play #{i}/#{args.num_selfplay_iterations}…")
          self_play(env, args)
        end)

      samples = Enum.flat_map(trajectories, &to_unroll_samples(&1, args))
      notify.("  amostras de unroll: #{length(samples)}")

      Enum.each(1..args.num_epochs, fn ep ->
        loss = train(samples, args)
        notify.("  epoch #{ep}/#{args.num_epochs} — loss: #{Float.round(loss, 5)}")
      end)

      Net.save(it)
      notify.("  modelo salvo (it #{it})")
    end)
  end

  def self_play(env, args) do
    start = Enum.random(env.start_min..(env.end_idx - env.max_steps - 1))
    state = TradingEnv.initial_state(env, start)
    roll(env, args, state, [])
  end

  defp roll(env, args, state, hist) do
    obs   = TradingEnv.encode(env, state) |> Nx.reshape({1, env.n_channels, 1, env.window})
    valid = TradingEnv.valid_actions(env, state)

    probs = MCTS.search(obs, valid, args)

    action =
      probs
      |> Utils.apply_temperature(args.temperature)
      |> Utils.mask_and_normalize(valid)
      |> Utils.sample_action(args.action_size)

    {next, reward, done?} = TradingEnv.step(env, state, action)

    obs2 = Nx.squeeze(obs, axes: [0])
    hist = [%{obs: obs2, action: action, policy: probs, reward: reward} | hist]

    if done?, do: Enum.reverse(hist), else: roll(env, args, next, hist)
  end

  defp with_value_targets(traj, gamma) do
    {out, _g} =
      traj
      |> Enum.reverse()
      |> Enum.map_reduce(0.0, fn step, g_next ->
        g = step.reward + gamma * g_next
        {Map.put(step, :value, g), g}
      end)

    Enum.reverse(out)
  end

  defp to_unroll_samples(traj, args) do
    traj = with_value_targets(traj, args.gamma)
    k    = args.k_unroll
    n    = length(traj)
    arr  = List.to_tuple(traj)

    0..(n - k - 1)
    |> Enum.map(fn j ->
      window = for i <- j..(j + k), do: elem(arr, i)

      %{
        obs:      hd(window).obs,
        actions:  Enum.slice(window, 0, k) |> Enum.map(& &1.action),
        policies: Enum.map(window, & &1.policy),
        values:   Enum.map(window, & &1.value),
        rewards:  Enum.slice(window, 1, k) |> Enum.map(& &1.reward)
      }
    end)
  end

  def train(samples, args) do
    k = args.k_unroll
    a = args.action_size

    losses =
      samples
      |> Enum.shuffle()
      |> Enum.chunk_every(args.batch_size, args.batch_size, :discard)
      |> Enum.map(fn batch ->
        obs =
          batch
          |> Enum.map(&Nx.new_axis(&1.obs, 0))
          |> Nx.concatenate(axis: 0)

        actions_oh =
          (for step <- 0..(k - 1) do
             batch |> Enum.map(fn s -> onehot(Enum.at(s.actions, step), a) end) |> Nx.stack()
           end)
          |> Nx.stack()

        policies =
          (for step <- 0..k do
             batch |> Enum.map(fn s -> Nx.tensor(Enum.at(s.policies, step), type: :f32) end) |> Nx.stack()
           end)
          |> Nx.stack()

        values =
          (for step <- 0..k do
             batch |> Enum.map(fn s -> Nx.tensor([Enum.at(s.values, step)], type: :f32) end) |> Nx.stack()
           end)
          |> Nx.stack()

        rewards =
          (for step <- 0..(k - 1) do
             batch |> Enum.map(fn s -> Nx.tensor([Enum.at(s.rewards, step)], type: :f32) end) |> Nx.stack()
           end)
          |> Nx.stack()

        Net.train_step(obs, actions_oh, policies, values, rewards)
      end)

    if losses == [], do: 0.0, else: Enum.sum(losses) / length(losses)
  end

  defp onehot(a, n) do
    0..(n - 1) |> Enum.map(fn i -> if i == a, do: 1.0, else: 0.0 end) |> Nx.tensor(type: :f32)
  end
end
