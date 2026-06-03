defmodule Inferenzbox.Queries.StockQuery do
  import Ecto.Query
  alias Inferenzbox.Repo
  alias Inferenzbox.Schemas.StockSchema

  def list(opts \\ []) do
    StockSchema
    |> maybe_filter_sector(opts[:sector])
    |> maybe_filter_type(opts[:share_type])
    |> maybe_search(opts[:search])
    |> order_by([s], asc: s.symbol)
    |> Repo.all()
  end

  def count, do: Repo.aggregate(StockSchema, :count)

  def upsert_all(stocks) when is_list(stocks) do
    now_naive = NaiveDateTime.utc_now() |> NaiveDateTime.truncate(:second)
    now_utc   = DateTime.utc_now() |> DateTime.truncate(:second)

    rows =
      Enum.map(stocks, fn s ->
        %{
          id:          Ecto.UUID.generate(),
          symbol:      s.symbol,
          name:        s.name,
          sector:      s.sector,
          logo_url:    s.logo_url,
          share_type:  s.share_type,
          last_price:  s[:last_price],
          change_pct:  s[:change_pct],
          volume:      s[:volume],
          market_cap:  s[:market_cap],
          synced_at:   now_utc,
          inserted_at: now_naive,
          updated_at:  now_naive
        }
      end)

    Repo.insert_all(
      StockSchema,
      rows,
      on_conflict: {:replace, [:name, :sector, :logo_url, :share_type,
                               :last_price, :change_pct, :volume, :market_cap,
                               :synced_at, :updated_at]},
      conflict_target: [:symbol]
    )
  end

  defp maybe_filter_sector(q, nil), do: q
  defp maybe_filter_sector(q, ""),  do: q
  defp maybe_filter_sector(q, s),   do: where(q, [s], s.sector == ^s)

  defp maybe_filter_type(q, nil), do: q
  defp maybe_filter_type(q, ""),  do: q
  defp maybe_filter_type(q, t),   do: where(q, [s], s.share_type == ^t)

  defp maybe_search(q, nil), do: q
  defp maybe_search(q, ""),  do: q
  defp maybe_search(q, term) do
    p = "%#{term}%"
    where(q, [s], ilike(s.symbol, ^p) or ilike(s.name, ^p))
  end
end
