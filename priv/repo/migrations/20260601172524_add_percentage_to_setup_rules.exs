defmodule Inferenzbox.Repo.Migrations.AddPercentageToSetupRules do
  use Ecto.Migration

  def change do
    alter table(:setup_rules) do
      add :percentage, :integer, null: false, default: 0
    end
  end
end
