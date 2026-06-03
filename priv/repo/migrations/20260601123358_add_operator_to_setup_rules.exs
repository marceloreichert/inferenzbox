defmodule Inferenzbox.Repo.Migrations.AddOperatorToSetupRules do
  use Ecto.Migration

  def change do
    alter table(:setup_rules) do
      add :operator, :string, null: false, default: "gt"
    end
  end
end
