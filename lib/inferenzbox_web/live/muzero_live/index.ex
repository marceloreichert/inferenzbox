defmodule InferenzboxWeb.MuzeroLive.Index do
  use InferenzboxWeb, :live_view

  alias Inferenzbox.Muzero.TrainingServer

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: TrainingServer.subscribe()

    server_state = TrainingServer.state()

    {:ok,
     assign(socket,
       status:      server_state.status,
       logs:        server_state.logs,
       backtest:    server_state.backtest,
       started_at:  server_state.started_at,
       finished_at: server_state.finished_at
     )}
  end

  @impl true
  def handle_event("start_training", _params, socket) do
    case TrainingServer.start_training() do
      :ok ->
        {:noreply, assign(socket,
          status: :training, logs: [], backtest: nil,
          started_at: DateTime.utc_now(), finished_at: nil)}

      {:error, :already_training} ->
        {:noreply, socket}
    end
  end

  @impl true
  def handle_event("clear_logs", _params, socket) do
    {:noreply, assign(socket, logs: [])}
  end

  @impl true
  def handle_info({:muzero, {:log, msg}}, socket) do
    {:noreply, assign(socket, logs: socket.assigns.logs ++ [msg])}
  end

  @impl true
  def handle_info({:muzero, {:status, status}}, socket) do
    finished_at = if status in [:done, :error], do: DateTime.utc_now(), else: nil
    {:noreply, assign(socket, status: status, finished_at: finished_at)}
  end

  @impl true
  def handle_info({:muzero, {:backtest, result}}, socket) do
    {:noreply, assign(socket, backtest: result)}
  end

  # ── helpers de view ─────────────────────────────────────────────────────────

  defp status_label(:idle),     do: "Aguardando"
  defp status_label(:training), do: "Treinando…"
  defp status_label(:done),     do: "Concluído"
  defp status_label(:error),    do: "Erro"

  defp status_color(:idle),     do: "bg-gray-100 text-gray-600"
  defp status_color(:training), do: "bg-blue-100 text-blue-700"
  defp status_color(:done),     do: "bg-green-100 text-green-700"
  defp status_color(:error),    do: "bg-red-100 text-red-700"

  defp log_line_class(line) do
    cond do
      String.starts_with?(line, "ERRO")        -> "text-red-400"
      String.starts_with?(line, "iteração")    -> "text-yellow-300 font-semibold"
      String.contains?(line, "loss:")          -> "text-green-300"
      String.contains?(line, "salvo")          -> "text-cyan-300"
      String.contains?(line, "vitórias")       -> "text-purple-300 font-semibold"
      String.contains?(line, "Backtest")       -> "text-blue-300"
      true                                     -> "text-gray-200"
    end
  end

  defp pct(f), do: "#{Float.round(f * 100, 2)}%"

  defp elapsed(nil, _), do: nil
  defp elapsed(started_at, finished_at) do
    ended = finished_at || DateTime.utc_now()
    diff  = DateTime.diff(ended, started_at, :second)
    mm    = div(diff, 60)
    ss    = rem(diff, 60)
    :io_lib.format("~2..0B:~2..0B", [mm, ss]) |> IO.iodata_to_binary()
  end
end
