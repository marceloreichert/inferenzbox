defmodule Inferenzbox.Repo.Migrations.CreateTickData do
  use Ecto.Migration

  def change do
    create table(:tick_data, primary_key: false) do
      add :id,        :binary_id, primary_key: true
      add :stock_id,  references(:stocks, type: :binary_id, on_delete: :delete_all), null: false
      add :timestamp, :naive_datetime, null: false
      add :interval,  :string, null: false, default: "1m"
      add :open,      :float
      add :high,      :float
      add :low,       :float
      add :close,     :float
      add :volume,    :bigint

      timestamps(type: :naive_datetime)
    end

    create unique_index(:tick_data, [:stock_id, :timestamp, :interval])
    create index(:tick_data, [:stock_id, :timestamp])
  end
end
