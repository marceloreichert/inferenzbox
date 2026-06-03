defmodule Inferenzbox.Queries.SetupQuery do
  import Ecto.Query
  alias Inferenzbox.Repo
  alias Inferenzbox.Schemas.SetupSchema

  def ordered do
    from s in SetupSchema, order_by: [asc: s.name]
  end

  def by_id(id) do
    from s in SetupSchema, where: s.id == ^id
  end

  def list_setups do
    ordered() |> Repo.all()
  end

  def get_setup!(id) do
    by_id(id) |> Repo.one!()
  end

  def create_setup(attrs) do
    %SetupSchema{}
    |> SetupSchema.changeset(attrs)
    |> Repo.insert()
  end

  def update_setup(%SetupSchema{} = setup, attrs) do
    setup
    |> SetupSchema.changeset(attrs)
    |> Repo.update()
  end

  def delete_setup(%SetupSchema{} = setup), do: Repo.delete(setup)

  def change_setup(%SetupSchema{} = setup, attrs \\ %{}) do
    SetupSchema.changeset(setup, attrs)
  end
end
