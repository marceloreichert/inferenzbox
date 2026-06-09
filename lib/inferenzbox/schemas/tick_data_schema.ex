defmodule Inferenzbox.Schemas.TickDataSchema do
  use Inferenzbox.Schema
  import Ecto.Changeset

  alias Inferenzbox.Schemas.StockSchema

  schema "tick_data" do
    belongs_to :stock, StockSchema

    field :timestamp, :naive_datetime
    field :interval,  :string
    field :open,      :float
    field :high,      :float
    field :low,       :float
    field :close,     :float
    field :volume,    :integer

    timestamps(type: :naive_datetime)
  end

  def changeset(tick, attrs) do
    tick
    |> cast(attrs, [:stock_id, :timestamp, :interval, :open, :high, :low, :close, :volume])
    |> validate_required([:stock_id, :timestamp, :interval])
    |> unique_constraint([:stock_id, :timestamp, :interval])
  end
end
