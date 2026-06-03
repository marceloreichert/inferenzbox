defmodule Inferenzbox.Repo.Migrations.CreateSetups do
  use Ecto.Migration

  def change do
    create table(:setups, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :candles_count, :integer, null: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:setups, [:name])
  end
end
