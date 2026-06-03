defmodule Inferenzbox.Repo do
  use Ecto.Repo,
    otp_app: :inferenzbox,
    adapter: Ecto.Adapters.Postgres
end
