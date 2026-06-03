defmodule InferenzboxWeb.SetupLive.Index do
  use InferenzboxWeb, :live_view

  alias Inferenzbox.Queries.SetupQuery
  alias Inferenzbox.Queries.SetupRuleQuery
  alias Inferenzbox.Schemas.SetupRuleSchema

  @candle_part_labels %{
    "open" => "Abertura",
    "high" => "Máxima",
    "low" => "Mínima",
    "close" => "Fechamento"
  }

  @operator_labels %{
    "gt" => "maior que",
    "lt" => "menor que",
    "eq" => "igual a"
  }

  def candle_part_label(part), do: Map.get(@candle_part_labels, part, part)
  def operator_label(op), do: Map.get(@operator_labels, op, op)

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       setups: SetupQuery.list_setups(),
       selected_setup: nil,
       existing_rules: [],
       new_forms: [],
       next_key: 0,
       chart_spec: "{}",
       candle_parts: SetupRuleSchema.candle_parts(),
       operators: SetupRuleSchema.operators()
     )
     }
  end

  @impl true
  def handle_params(%{"id" => id}, _uri, socket) do
    setup = SetupQuery.get_setup!(id)
    existing_rules = SetupRuleQuery.list_by_setup(id)
    spec = build_chart_spec(setup.candle_types, existing_rules)
    {:noreply, assign(socket, selected_setup: setup, existing_rules: existing_rules, new_forms: [], next_key: 0, chart_spec: spec)}
  end

  def handle_params(_params, _uri, socket) do
    {:noreply, assign(socket, selected_setup: nil, existing_rules: [], new_forms: [], next_key: 0, chart_spec: "{}")}
  end

  @impl true
  def handle_event("delete", %{"id" => id}, socket) do
    setup = SetupQuery.get_setup!(id)
    {:ok, _} = SetupQuery.delete_setup(setup)

    selected_gone = socket.assigns.selected_setup && socket.assigns.selected_setup.id == id

    socket =
      socket
      |> assign(:setups, SetupQuery.list_setups())
      |> assign(:selected_setup, nil)
      |> assign(:existing_rules, [])
      |> assign(:new_forms, [])

    {:noreply, if(selected_gone, do: push_patch(socket, to: ~p"/setups"), else: socket)}
  end

  def handle_event("add_rule", _params, socket) do
    key = socket.assigns.next_key
    form = to_form(SetupRuleSchema.changeset(%SetupRuleSchema{}, %{}))
    {:noreply, assign(socket, new_forms: socket.assigns.new_forms ++ [{key, form}], next_key: key + 1)}
  end

  def handle_event("remove_new_rule", %{"key" => key_str}, socket) do
    key = String.to_integer(key_str)
    new_forms = Enum.reject(socket.assigns.new_forms, fn {k, _} -> k == key end)
    {:noreply, assign(socket, new_forms: new_forms)}
  end

  def handle_event("delete_rule", %{"id" => id}, socket) do
    rule = SetupRuleQuery.get_by_id!(id)
    {:ok, _} = SetupRuleQuery.delete_rule(rule)
    existing_rules = SetupRuleQuery.list_by_setup(socket.assigns.selected_setup.id)
    {:noreply, assign(socket, existing_rules: existing_rules)}
  end

  def handle_event("save_rules", params, socket) do
    setup_id = socket.assigns.selected_setup.id

    existing_results =
      params
      |> Map.get("existing", %{})
      |> Enum.map(fn {id, attrs} ->
        SetupRuleQuery.update_rule(SetupRuleQuery.get_by_id!(id), attrs)
      end)

    new_results =
      params
      |> Map.get("new", %{})
      |> Enum.sort_by(fn {k, _} -> String.to_integer(k) end)
      |> Enum.map(fn {_key, attrs} -> SetupRuleQuery.create_rule(setup_id, attrs) end)

    all_ok = Enum.all?(existing_results ++ new_results, &match?({:ok, _}, &1))

    if all_ok do
      existing_rules = SetupRuleQuery.list_by_setup(setup_id)
      spec = build_chart_spec(socket.assigns.selected_setup.candle_types, existing_rules)
      {:noreply, socket |> assign(existing_rules: existing_rules, new_forms: [], chart_spec: spec) |> put_flash(:info, "Regras salvas.")}
    else
      {:noreply, put_flash(socket, :error, "Erro ao salvar regras.")}
    end
  end

  # ── VegaLite Candlestick Chart ───────────────────────────────────────────

  def build_chart_spec([], _rules), do: "{}"

  def build_chart_spec(candle_types, rules) do
    n = length(candle_types)
    domain = Enum.map(1..n, &"C#{&1}")
    ohlc_map = compute_ohlc(candle_types, rules)

    candles_data =
      candle_types
      |> Enum.with_index(1)
      |> Enum.map(fn {type, i} ->
        ohlc = Map.get(ohlc_map, i)
        %{candle: "C#{i}", open: ohlc["open"], close: ohlc["close"],
          high: ohlc["high"], low: ohlc["low"], color: candle_color(type)}
      end)

    conn_data =
      Enum.map(rules, fn rule ->
        o1 = Map.get(ohlc_map, rule.posicao1, %{})
        o2 = Map.get(ohlc_map, rule.posicao2, %{})
        %{x1: "C#{rule.posicao1}", y1: Map.get(o1, rule.candle1, 50),
          x2: "C#{rule.posicao2}", y2: Map.get(o2, rule.candle2, 50)}
      end)

    y_scale   = %{domain: [0, 100]}
    x_enc     = fn f -> %{field: f, type: "ordinal", scale: %{domain: domain}, axis: %{title: nil, labelFontSize: 10}} end
    color_enc = %{field: "color", type: "nominal", scale: nil, legend: nil}

    wick_layer = %{
      mark: %{type: "rule", strokeWidth: 1.5},
      encoding: %{x: x_enc.("candle"), y: %{field: "low", type: "quantitative", scale: y_scale, axis: nil}, y2: %{field: "high"}, color: color_enc}
    }

    body_layer = %{
      mark: %{type: "bar", width: %{band: 0.6}},
      encoding: %{x: x_enc.("candle"), y: %{field: "open", type: "quantitative", scale: y_scale, axis: nil}, y2: %{field: "close"}, color: color_enc}
    }

    conn_layer =
      if conn_data == [] do
        []
      else
        [%{
          data: %{values: conn_data},
          mark: %{type: "rule", strokeDash: [4, 2], color: "#94a3b8", strokeWidth: 1.5},
          encoding: %{
            x: %{field: "x1", type: "ordinal", scale: %{domain: domain}},
            x2: %{field: "x2"},
            y: %{field: "y1", type: "quantitative", scale: y_scale, axis: nil},
            y2: %{field: "y2"}
          }
        }]
      end

    %{
      "$schema": "https://vega.github.io/schema/vega-lite/v5.json",
      width: %{step: 50}, height: 130, background: nil, padding: 5,
      config: %{view: %{stroke: nil}},
      data: %{values: candles_data},
      layer: conn_layer ++ [wick_layer, body_layer]
    }
    |> Jason.encode!()
  end

  # Computa os valores OHLC de cada candle.
  # C1 usa valores canônicos do tipo; os demais são ajustados pelas regras.
  defp compute_ohlc(candle_types, rules) do
    initial =
      candle_types
      |> Enum.with_index(1)
      |> Enum.map(fn {type, i} -> {i, base_ohlc(type)} end)
      |> Map.new()

    Enum.reduce(rules, initial, fn rule, acc ->
      ref   = Map.get(acc, rule.posicao2)
      target = Map.get(acc, rule.posicao1)

      if ref && target do
        ref_val  = Map.get(ref, rule.candle2, 50)
        pct      = (rule.percentage || 0) / 100.0
        required = ref_val * (1.0 + pct)

        new_val =
          case rule.operator do
            "gt" -> min(required * 1.25, 96.0)
            "lt" -> max(required * 0.75, 4.0)
            _    -> required
          end
          |> round()

        updated = target |> Map.put(rule.candle1, new_val) |> fix_ohlc()
        Map.put(acc, rule.posicao1, updated)
      else
        acc
      end
    end)
  end

  defp base_ohlc("alta"),   do: %{"open" => 28, "close" => 68, "high" => 78, "low" => 18}
  defp base_ohlc("baixa"),  do: %{"open" => 68, "close" => 28, "high" => 78, "low" => 18}
  defp base_ohlc("neutro"), do: %{"open" => 48, "close" => 52, "high" => 64, "low" => 36}
  defp base_ohlc(_),        do: %{"open" => 48, "close" => 52, "high" => 64, "low" => 36}

  # Garante high >= max(o,c)+margem e low <= min(o,c)-margem
  defp fix_ohlc(%{"open" => o, "close" => c, "high" => h, "low" => l} = ohlc) do
    top = max(o, c)
    bot = min(o, c)
    ohlc
    |> Map.put("high", min(max(h, top + 5), 98))
    |> Map.put("low",  max(min(l, bot - 5), 2))
  end
  defp fix_ohlc(ohlc), do: ohlc

  defp candle_color("alta"),   do: "#22c55e"
  defp candle_color("baixa"),  do: "#ef4444"
  defp candle_color("neutro"), do: "#9ca3af"
  defp candle_color(_),        do: "#d1d5db"
end
