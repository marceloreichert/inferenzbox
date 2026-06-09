defmodule Inferenzbox.Muzero.Net do
  import Axon
  import Nx.Defn

  # ── modelos ────────────────────────────────────────────────────────────────

  defp repr_model(cfg) do
    input("obs", shape: {nil, cfg.n_channels, 1, cfg.window})
    |> conv(cfg.hidden, kernel_size: {1, 3}, padding: :same, channels: :first, use_bias: false)
    |> relu()
    |> conv(cfg.hidden, kernel_size: {1, 3}, padding: :same, channels: :first, use_bias: false)
    |> relu()
    |> flatten()
    |> dense(cfg.latent_dim)
  end

  defp dyn_model(cfg) do
    sa = input("sa", shape: {nil, cfg.latent_dim + cfg.action_size})
    trunk = sa |> dense(cfg.hidden) |> relu() |> dense(cfg.hidden) |> relu()
    Axon.container({trunk |> dense(cfg.latent_dim), trunk |> dense(1)})
  end

  defp pred_model(cfg) do
    s = input("s", shape: {nil, cfg.latent_dim})
    trunk = s |> dense(cfg.hidden) |> relu()
    Axon.container({trunk |> dense(cfg.action_size), trunk |> dense(1)})
  end

  # ── ciclo de vida ──────────────────────────────────────────────────────────

  def start_link(cfg, learning_rate) do
    # Funções brutas (sem JIT): quando chamadas dentro de EXLA.jit, os
    # inputs são Nx.Defn.Expr e dispatch vai para Nx.Defn.Expr.conv/dense/...
    # em vez de EXLA.Backend.conv que exigiria tensores concretos.
    {h_init_fn, h_pred_fn} = Axon.Compiler.build(repr_model(cfg), mode: :inference)
    {g_init_fn, g_pred_fn} = Axon.Compiler.build(dyn_model(cfg),  mode: :inference)
    {f_init_fn, f_pred_fn} = Axon.Compiler.build(pred_model(cfg), mode: :inference)

    params = %{
      h: Nx.Defn.jit_apply(h_init_fn, [Nx.template({1, cfg.n_channels, 1, cfg.window}, :f32), %{}]),
      g: Nx.Defn.jit_apply(g_init_fn, [Nx.template({1, cfg.latent_dim + cfg.action_size}, :f32), %{}]),
      f: Nx.Defn.jit_apply(f_init_fn, [Nx.template({1, cfg.latent_dim}, :f32), %{}])
    }

    # Versões JIT para inferência (inputs concretos — sem conflito)
    h_pred = Nx.Defn.jit(h_pred_fn)
    g_pred = Nx.Defn.jit(g_pred_fn)
    f_pred = Nx.Defn.jit(f_pred_fn)

    {opt_init, opt_update} = Polaris.Optimizers.adam(learning_rate: learning_rate)
    opt_state = opt_init.(params)

    # Compila forward + backward + update como UM único programa XLA.
    # Todos os inputs (incluindo obs) são abstratos dentro do EXLA.jit,
    # portanto Nx.conv/dense/... despacham para Nx.Defn.Expr.* (não EXLA.Backend.*).
    step_fn = EXLA.jit(fn params, opt_state, obs, actions_oh, policies, values, rewards ->
      {loss, grads} = Nx.Defn.value_and_grad(params, fn p ->
        loss_unroll(p, h_pred_fn, g_pred_fn, f_pred_fn, cfg.k_unroll,
                    obs, actions_oh, policies, values, rewards)
      end)

      {updates, new_opt_state} = opt_update.(grads, opt_state, params)
      new_params = Polaris.Updates.apply_updates(params, updates)
      {loss, new_params, new_opt_state}
    end)

    Agent.start_link(fn ->
      %{cfg: cfg, params: params,
        h_pred: h_pred, g_pred: g_pred, f_pred: f_pred,
        opt_state: opt_state, step_fn: step_fn}
    end, name: __MODULE__)
  end

  defp state, do: Agent.get(__MODULE__, & &1)

  # ── inferência (MCTS) ──────────────────────────────────────────────────────

  def representation(obs) do
    s = state()
    s.h_pred.(s.params.h, %{"obs" => obs}) |> scale_hidden()
  end

  def dynamics(latent, action) do
    s  = state()
    oh = action_onehot(action, s.cfg.action_size)
    sa = Nx.concatenate([latent, oh], axis: 1)

    {next_raw, reward} = s.g_pred.(s.params.g, %{"sa" => sa})
    {scale_hidden(next_raw), Nx.to_number(Nx.reshape(reward, {}))}
  end

  def prediction(latent) do
    s = state()
    {logits, value} = s.f_pred.(s.params.f, %{"s" => latent})

    probs =
      logits
      |> Axon.Activations.softmax(axis: 1)
      |> Nx.squeeze(axes: [0])
      |> Nx.to_flat_list()

    {probs, Nx.to_number(Nx.reshape(value, {}))}
  end

  # ── treino ─────────────────────────────────────────────────────────────────

  def train_step(obs, actions_oh, policies, values, rewards) do
    %{params: params, opt_state: opt_state, step_fn: step_fn} = state()

    {loss, new_params, new_opt} =
      step_fn.(params, opt_state, obs, actions_oh, policies, values, rewards)

    Agent.update(__MODULE__, fn st -> %{st | params: new_params, opt_state: new_opt} end)
    Nx.to_number(loss)
  end

  defp loss_unroll(p, hp, gp, fp, k, obs, actions_oh, policies, values, rewards) do
    s0 = scale_hidden(hp.(p.h, %{"obs" => obs}))

    {pl0, vl0} = fp.(p.f, %{"s" => s0})
    loss0 = Nx.add(ce(pl0, policies[0]), mse(vl0, values[0]))

    {_s, total} =
      Enum.reduce(0..(k - 1), {s0, loss0}, fn step, {s, acc} ->
        sa = Nx.concatenate([s, actions_oh[step]], axis: 1)
        {next_raw, r} = gp.(p.g, %{"sa" => sa})
        next = next_raw |> scale_hidden() |> scale_gradient(0.5)
        {pl, vl} = fp.(p.f, %{"s" => next})

        step_loss =
          mse(r, rewards[step])
          |> Nx.add(ce(pl, policies[step + 1]))
          |> Nx.add(mse(vl, values[step + 1]))

        {next, Nx.add(acc, step_loss)}
      end)

    total
  end

  def save(it) do
    File.mkdir_p!("models")
    File.write!("models/muzero_#{it}.nx", Nx.serialize(state().params))
  end

  def load(it) do
    params = "models/muzero_#{it}.nx" |> File.read!() |> Nx.deserialize()
    Agent.update(__MODULE__, fn st -> %{st | params: params} end)
  end

  # ── helpers ────────────────────────────────────────────────────────────────

  defn scale_hidden(x) do
    min = Nx.reduce_min(x, axes: [1], keep_axes: true)
    max = Nx.reduce_max(x, axes: [1], keep_axes: true)
    (x - min) / (max - min + 1.0e-5)
  end

  defn scale_gradient(x, s) do
    s * x + stop_grad((1.0 - s) * x)
  end

  defp ce(logits, target) do
    logits
    |> Axon.Activations.log_softmax(axis: 1)
    |> Nx.multiply(target)
    |> Nx.sum(axes: [1])
    |> Nx.mean()
    |> Nx.negate()
  end

  defp mse(pred, target), do: pred |> Nx.subtract(target) |> Nx.pow(2) |> Nx.mean()

  defp action_onehot(a, n) do
    0..(n - 1)
    |> Enum.map(fn i -> if i == a, do: 1.0, else: 0.0 end)
    |> Nx.tensor(type: :f32)
    |> Nx.reshape({1, n})
  end
end
