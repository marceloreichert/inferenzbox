defmodule Inferenzbox.Repo.Migrations.CreateTickers do
  use Ecto.Migration

  def change do
    create table(:tickers, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :symbol, :string, null: false
      add :name, :string
      add :sector, :string
      add :logo_url, :string
      add :type, :string

      timestamps(type: :utc_datetime)
    end

    create unique_index(:tickers, [:symbol])
    create index(:tickers, [:sector])
  end
end
