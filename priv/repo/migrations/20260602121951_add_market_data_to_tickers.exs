defmodule Inferenzbox.Repo.Migrations.AddMarketDataToTickers do
  use Ecto.Migration

  def change do
    alter table(:tickers) do
      add :last_price,   :float
      add :change_pct,   :float
      add :volume,       :bigint
      add :market_cap,   :float
      add :synced_at,    :utc_datetime
    end
  end
end
