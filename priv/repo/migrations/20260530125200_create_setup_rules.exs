defmodule Inferenzbox.Repo.Migrations.CreateSetupRules do
  use Ecto.Migration

  def change do
    create table(:setup_rules, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :setup_id, references(:setups, type: :binary_id, on_delete: :delete_all), null: false
      add :candle_position, :integer, null: false
      add :posicao1, :integer, null: false
      add :candle1, :string, null: false
      add :posicao2, :integer, null: false
      add :candle2, :string, null: false

      timestamps(type: :utc_datetime)
    end

    create index(:setup_rules, [:setup_id])
    create unique_index(:setup_rules, [:setup_id, :candle_position])
  end
end
