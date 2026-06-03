defmodule Inferenzbox.Schemas.SetupRuleSchema do
  use Inferenzbox.Schema
  import Ecto.Changeset

  alias Inferenzbox.Schemas.SetupSchema

  schema "setup_rules" do
    field :candle_position, :integer
    field :posicao1, :integer
    field :candle1, :string
    field :operator, :string
    field :percentage, :integer, default: 0
    field :posicao2, :integer
    field :candle2, :string

    belongs_to :setup, SetupSchema

    timestamps()
  end

  @candle_parts ~w(open high low close)
  @operators ~w(gt lt eq)

  def candle_parts, do: @candle_parts
  def operators, do: @operators

  def changeset(rule, attrs) do
    rule
    |> cast(attrs, [:setup_id, :candle_position, :posicao1, :candle1, :operator, :percentage, :posicao2, :candle2])
    |> validate_required([:setup_id, :candle_position, :posicao1, :candle1, :operator, :posicao2, :candle2])
    |> validate_number(:percentage, greater_than_or_equal_to: 0)
    |> validate_number(:posicao1, greater_than: 0)
    |> validate_number(:posicao2, greater_than: 0)
    |> validate_inclusion(:candle1, @candle_parts)
    |> validate_inclusion(:candle2, @candle_parts)
    |> validate_inclusion(:operator, @operators)
    |> unique_constraint([:setup_id, :candle_position])
  end
end
