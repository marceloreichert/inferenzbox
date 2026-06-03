defmodule Inferenzbox.Queries.SetupRuleQuery do
  import Ecto.Query
  alias Inferenzbox.Repo
  alias Inferenzbox.Schemas.SetupRuleSchema

  def by_setup(setup_id) do
    from r in SetupRuleSchema,
      where: r.setup_id == ^setup_id,
      order_by: [asc: r.candle_position]
  end

  def list_by_setup(setup_id) do
    by_setup(setup_id) |> Repo.all()
  end

  def get_by_id!(id), do: Repo.get!(SetupRuleSchema, id)

  def get_by_setup_and_position(setup_id, position) do
    Repo.get_by(SetupRuleSchema, setup_id: setup_id, candle_position: position)
  end

  def max_position(setup_id) do
    from(r in SetupRuleSchema, where: r.setup_id == ^setup_id, select: max(r.candle_position))
    |> Repo.one()
    |> Kernel.||(0)
  end

  def create_rule(setup_id, attrs) do
    pos = max_position(setup_id) + 1
    %SetupRuleSchema{}
    |> SetupRuleSchema.changeset(Map.merge(attrs, %{"setup_id" => setup_id, "candle_position" => pos}))
    |> Repo.insert()
  end

  def update_rule(%SetupRuleSchema{} = rule, attrs) do
    rule
    |> SetupRuleSchema.changeset(attrs)
    |> Repo.update()
  end

  def delete_rule(%SetupRuleSchema{} = rule), do: Repo.delete(rule)

  def upsert_rule(setup_id, position, attrs) do
    case get_by_setup_and_position(setup_id, position) do
      nil -> %SetupRuleSchema{}
      existing -> existing
    end
    |> SetupRuleSchema.changeset(Map.merge(attrs, %{"setup_id" => setup_id, "candle_position" => position}))
    |> Repo.insert_or_update()
  end
end
