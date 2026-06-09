defmodule Inferenzbox.Muzero.MCTS do
  alias Inferenzbox.Muzero.{Net, Utils}

  defmodule Node do
    defstruct [
      :id, :latent, :parent_id, :action_taken,
      prior: 0.0, reward: 0.0,
      visit_count: 0, value_sum: 0.0,
      children_ids: [], expanded: false
    ]
  end

  defmodule Tree do
    use Agent

    def start_link, do: Agent.start_link(fn -> {%{}, 0} end)
    def stop(t), do: Agent.stop(t)

    def put(t, node) do
      Agent.get_and_update(t, fn {nodes, id} ->
        {id, {Map.put(nodes, id, %{node | id: id}), id + 1}}
      end)
    end

    def get(t, id), do: Agent.get(t, fn {n, _} -> Map.fetch!(n, id) end)
    def upd(t, id, f), do: Agent.update(t, fn {n, i} -> {Map.update!(n, id, f), i} end)
  end

  def search(obs, valid, args) do
    {:ok, tree} = Tree.start_link()

    s0 = Net.representation(obs)
    root_id = Tree.put(tree, %Node{latent: s0, parent_id: nil, action_taken: nil, visit_count: 1})

    expand(tree, root_id, valid, _noise = true, args)

    Enum.each(1..args.num_mcts_searches, fn _ ->
      leaf_id = select(tree, root_id)
      leaf    = Tree.get(tree, leaf_id)
      parent  = Tree.get(tree, leaf.parent_id)

      {latent, reward} = Net.dynamics(parent.latent, leaf.action_taken)

      Tree.upd(tree, leaf_id, fn n -> %{n | latent: latent, reward: reward} end)

      value = expand(tree, leaf_id, _valid = nil, _noise = false, args)

      backpropagate(tree, leaf_id, value, args.gamma)
    end)

    root  = Tree.get(tree, root_id)
    probs = List.duplicate(0.0, args.action_size)

    probs =
      Enum.reduce(root.children_ids, probs, fn cid, acc ->
        c = Tree.get(tree, cid)
        List.replace_at(acc, c.action_taken, c.visit_count * 1.0)
      end)

    total  = Enum.sum(probs)
    result = if total > 0, do: Enum.map(probs, &(&1 / total)), else: probs

    Tree.stop(tree)
    result
  end

  defp expand(tree, node_id, valid, noise, args) do
    node = Tree.get(tree, node_id)
    {policy, value} = Net.prediction(node.latent)

    policy = if valid,  do: Utils.mask_and_normalize(policy, valid), else: policy
    policy = if noise,  do: Utils.add_dirichlet_noise(policy, args) |> renorm(), else: policy

    child_ids =
      policy
      |> Enum.with_index()
      |> Enum.map(fn {prob, action} ->
        Tree.put(tree, %Node{
          parent_id: node_id, action_taken: action,
          prior: prob, expanded: false
        })
      end)

    Tree.upd(tree, node_id, fn n -> %{n | children_ids: child_ids, expanded: true} end)
    value
  end

  defp select(tree, node_id) do
    node = Tree.get(tree, node_id)

    if not node.expanded do
      node_id
    else
      best =
        Enum.max_by(node.children_ids, fn cid ->
          get_ucb(node, Tree.get(tree, cid))
        end)

      select(tree, best)
    end
  end

  defp backpropagate(tree, node_id, g, gamma) do
    node = Tree.get(tree, node_id)
    g2 = node.reward + gamma * g

    Tree.upd(tree, node_id, fn n ->
      %{n | value_sum: n.value_sum + g2, visit_count: n.visit_count + 1}
    end)

    if node.parent_id != nil, do: backpropagate(tree, node.parent_id, g2, gamma)
  end

  defp get_ucb(parent, child) do
    q = if child.visit_count == 0, do: 0.0, else: child.value_sum / child.visit_count
    q + 1.5 * (:math.sqrt(parent.visit_count) / (child.visit_count + 1)) * child.prior
  end

  defp renorm(list) do
    total = Enum.sum(list)
    if total > 0, do: Enum.map(list, &(&1 / total)), else: list
  end
end
