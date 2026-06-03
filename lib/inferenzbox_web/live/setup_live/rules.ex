defmodule InferenzboxWeb.SetupLive.Rules do
  use InferenzboxWeb, :live_view

  alias Inferenzbox.Queries.SetupQuery
  alias Inferenzbox.Queries.SetupRuleQuery
  alias Inferenzbox.Schemas.SetupRuleSchema

  @impl true
  def mount(%{"id" => setup_id}, _session, socket) do
    setup = SetupQuery.get_setup!(setup_id)
    existing = SetupRuleQuery.list_by_setup(setup_id) |> Map.new(&{&1.candle_position, &1})

    rule_forms =
      Enum.map(1..setup.candles_count, fn pos ->
        rule = Map.get(existing, pos, %SetupRuleSchema{})
        {pos, to_form(SetupRuleSchema.changeset(rule, %{}))}
      end)

    {:ok, assign(socket, setup: setup, rule_forms: rule_forms, saved: false)}
  end

  @impl true
  def handle_event("save", %{"rules" => rules_params}, socket) do
    setup_id = socket.assigns.setup.id

    results =
      Enum.map(rules_params, fn {pos_str, attrs} ->
        pos = String.to_integer(pos_str)
        SetupRuleQuery.upsert_rule(setup_id, pos, attrs)
      end)

    if Enum.all?(results, &match?({:ok, _}, &1)) do
      {:noreply,
       socket
       |> put_flash(:info, "Regras salvas com sucesso.")
       |> push_navigate(to: ~p"/setups")}
    else
      errors = Enum.filter(results, &match?({:error, _}, &1))

      rule_forms =
        Enum.map(errors, fn {:error, changeset} ->
          pos = Ecto.Changeset.get_field(changeset, :candle_position)
          {pos, to_form(changeset)}
        end)

      {:noreply, assign(socket, rule_forms: rule_forms)}
    end
  end
end
