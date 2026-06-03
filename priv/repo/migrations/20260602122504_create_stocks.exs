defmodule Inferenzbox.Repo.Migrations.CreateStocks do
  use Ecto.Migration

  def change do
    create table(:stocks, primary_key: false) do
      add :id,         :binary_id, primary_key: true
      add :symbol,     :string, null: false
      add :name,       :string
      add :sector,     :string
      add :logo_url,   :string
      add :share_type, :string
      add :last_price, :float
      add :change_pct, :float
      add :volume,     :bigint
      add :market_cap, :float
      add :synced_at,  :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create unique_index(:stocks, [:symbol])
    create index(:stocks, [:sector])
    create index(:stocks, [:share_type])
  end
end
