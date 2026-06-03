defmodule Inferenzbox.Schemas.StockSchema do
  use Inferenzbox.Schema
  import Ecto.Changeset

  schema "stocks" do
    field :symbol,     :string
    field :name,       :string
    field :sector,     :string
    field :logo_url,   :string
    field :share_type, :string   # "ON" | "PN" | "PNA" | "PNB" | "UNT"
    field :last_price, :float
    field :change_pct, :float
    field :volume,     :integer
    field :market_cap, :float
    field :synced_at,  :utc_datetime

    timestamps()
  end

  def changeset(stock, attrs) do
    stock
    |> cast(attrs, [:symbol, :name, :sector, :logo_url, :share_type,
                    :last_price, :change_pct, :volume, :market_cap, :synced_at])
    |> validate_required([:symbol])
    |> unique_constraint(:symbol)
  end
end
