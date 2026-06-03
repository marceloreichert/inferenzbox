defmodule Inferenzbox.Repo.Migrations.RedesignTickers do
  use Ecto.Migration

  def up do
    drop table(:tickers)

    create table(:tickers, primary_key: false) do
      add :id,               :binary_id, primary_key: true
      add :stock_id,         references(:stocks, type: :binary_id, on_delete: :delete_all), null: false
      add :price,            :float
      add :change,           :float
      add :change_pct,       :float
      add :open,             :float
      add :high,             :float
      add :low,              :float
      add :previous_close,   :float
      add :volume,           :bigint
      add :market_cap,       :float
      add :price_earnings,   :float
      add :earnings_per_share, :float
      add :week_52_high,     :float
      add :week_52_low,      :float
      add :synced_at,        :utc_datetime

      timestamps(type: :naive_datetime)
    end

    create unique_index(:tickers, [:stock_id])
    create index(:tickers, [:synced_at])
  end

  def down do
    drop table(:tickers)

    create table(:tickers, primary_key: false) do
      add :id,         :binary_id, primary_key: true
      add :symbol,     :string, null: false
      add :name,       :string
      add :sector,     :string
      add :logo_url,   :string
      add :type,       :string
      add :last_price, :float
      add :change_pct, :float
      add :volume,     :bigint
      add :market_cap, :float
      add :synced_at,  :utc_datetime

      timestamps(type: :naive_datetime)
    end

    create unique_index(:tickers, [:symbol])
  end
end
