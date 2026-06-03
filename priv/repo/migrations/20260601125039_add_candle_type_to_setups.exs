defmodule Inferenzbox.Repo.Migrations.AddCandleTypeToSetups do
  use Ecto.Migration

  def change do
    alter table(:setups) do
      add :candle_type, :string, null: false, default: "neutro"
    end
  end
end
