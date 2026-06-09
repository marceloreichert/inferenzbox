defmodule Inferenzbox.Queries.TickDataQuery do
  import Ecto.Query
  alias Inferenzbox.Repo
  alias Inferenzbox.Schemas.TickDataSchema

  def list_by_stock(stock_id, opts \\ []) do
    from(t in TickDataSchema,
      where: t.stock_id == ^stock_id,
      where: t.interval == ^Keyword.get(opts, :interval, "1m"),
      order_by: [asc: t.timestamp],
      limit: ^Keyword.get(opts, :limit, 500)
    )
    |> Repo.all()
  end

  def last_timestamp(stock_id, interval \\ "1m") do
    from(t in TickDataSchema,
      where: t.stock_id == ^stock_id and t.interval == ^interval,
      select: max(t.timestamp)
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
          timestamp:   r.timestamp,
          interval:    r.interval,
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
      TickDataSchema,
      entries,
      on_conflict: {:replace, [:open, :high, :low, :close, :volume, :updated_at]},
      conflict_target: [:stock_id, :timestamp, :interval]
    )
  end
end
