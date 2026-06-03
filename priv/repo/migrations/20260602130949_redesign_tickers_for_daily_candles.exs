defmodule Inferenzbox.Repo.Migrations.RedesignTickersForDailyCandles do
  use Ecto.Migration

  def up do
    drop unique_index(:tickers, [:stock_id])
    drop table(:tickers)

    create table(:tickers, primary_key: false) do
      add :id,       :binary_id, primary_key: true
      add :stock_id, references(:stocks, type: :binary_id, on_delete: :delete_all), null: false
      add :date,     :date, null: false
      add :open,     :float
      add :high,     :float
      add :low,      :float
      add :close,    :float
      add :volume,   :bigint

      timestamps(type: :naive_datetime)
    end

    create unique_index(:tickers, [:stock_id, :date])
    create index(:tickers, [:date])
  end

  def down do
    drop table(:tickers)
  end
end
