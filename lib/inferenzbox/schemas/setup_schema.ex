defmodule Inferenzbox.Schemas.SetupSchema do
  use Inferenzbox.Schema
  import Ecto.Changeset

  @fields_required [:name, :candles_count, :candle_types]
  @fields_optional []

  @candle_types ~w(alta baixa neutro)
  def candle_types, do: @candle_types

  schema "setups" do
    field :name, :string
    field :candles_count, :integer
    field :candle_types, {:array, :string}, default: []

    timestamps()
  end

  def changeset(setup, attrs) do
    setup
    |> cast(attrs, @fields_required ++ @fields_optional)
    |> validate_required([:name, :candles_count])
    |> validate_length(:name, min: 2, max: 100)
    |> validate_number(:candles_count, greater_than: 0)
    |> validate_candle_types()
    |> unique_constraint(:name)
  end

  defp validate_candle_types(changeset) do
    types = get_field(changeset, :candle_types) || []
    count = get_field(changeset, :candles_count) || 0

    cond do
      Enum.any?(types, &(&1 not in ["" | @candle_types])) ->
        add_error(changeset, :candle_types, "contém tipo inválido")
      length(types) != count and count > 0 ->
        add_error(changeset, :candle_types, "deve ter um tipo por candle")
      Enum.any?(types, &(&1 == "")) ->
        add_error(changeset, :candle_types, "deve ter um tipo por candle")
      true ->
        changeset
    end
  end
end
