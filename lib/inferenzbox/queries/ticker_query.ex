defmodule Inferenzbox.Queries.TickerQuery do
  import Ecto.Query
  alias Inferenzbox.Repo
  alias Inferenzbox.Schemas.TickerSchema

  def list_by_stock(stock_id, opts \\ []) do
    from(t in TickerSchema,
      where: t.stock_id == ^stock_id,
      order_by: [asc: t.date],
      limit: ^Keyword.get(opts, :limit, 365)
    )
    |> Repo.all()
  end

  def last_date(stock_id) do
    from(t in TickerSchema,
      where: t.stock_id == ^stock_id,
      select: max(t.date)
    )
    |> Repo.one()
  end

  def upsert_all(rows) when is_list(rows) do
    now = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)

    entries =
      Enum.map(rows, fn r ->
        %{
          id:          Ecto.UUID.generate(),
          stock_id:    r.stock_id,
          date:        r.date,
          open:        r[:open],
          high:        r[:high],
          low:         r[:low],
          close:       r[:close],
          volume:      r[:volume],
          inserted_at: now,
          updated_at:  now
        }
      end)

    Repo.insert_all(
      TickerSchema,
      entries,
      on_conflict: {:replace, [:open, :high, :low, :close, :volume, :updated_at]},
      conflict_target: [:stock_id, :date]
    )
  end
end
