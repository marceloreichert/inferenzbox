defmodule Inferenzbox.Schemas.TickerSchema do
  use Inferenzbox.Schema
  import Ecto.Changeset

  alias Inferenzbox.Schemas.StockSchema

  schema "tickers" do
    belongs_to :stock, StockSchema

    field :date,   :date
    field :open,   :float
    field :high,   :float
    field :low,    :float
    field :close,  :float
    field :volume, :integer

    timestamps(type: :naive_datetime)
  end

  def changeset(ticker, attrs) do
    ticker
    |> cast(attrs, [:stock_id, :date, :open, :high, :low, :close, :volume])
    |> validate_required([:stock_id, :date])
    |> unique_constraint([:stock_id, :date])
  end
end
