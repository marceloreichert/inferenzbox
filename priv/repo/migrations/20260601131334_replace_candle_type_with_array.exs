defmodule Inferenzbox.Repo.Migrations.ReplaceCandleTypeWithArray do
  use Ecto.Migration

  def up do
    alter table(:setups) do
      remove :candle_type
      add :candle_types, {:array, :string}, null: false, default: []
    end
  end

  def down do
    alter table(:setups) do
      remove :candle_types
      add :candle_type, :string, null: false, default: "neutro"
    end
  end
end
