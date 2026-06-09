# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Commands

```bash
mix setup              # Install deps, create/migrate DB, build assets (first-time setup)
mix phx.server         # Start dev server at localhost:4000
iex -S mix phx.server  # Start with interactive shell

mix test                         # Run all tests (auto-creates/migrates DB)
mix test test/path/to_test.exs   # Run a single test file
mix test --failed                # Re-run only previously failing tests

mix ecto.reset         # Drop and recreate the database
mix ecto.gen.migration migration_name_using_underscores  # Generate a new migration

mix precommit          # Run before committing: compile (warnings as errors), remove unused deps, format, test
```

## Architecture

**Inferenzbox** is a Phoenix 1.8 / LiveView app for Brazilian stock market (B3) analysis. It lets users define "setups" (candlestick pattern rules) and scan historical ticker data to find matches.

### Core domains

**Miner** (`lib/inferenzbox/miner/`) — periodic data ingestion from external APIs:
- `EventBehaviour` — a GenServer behaviour that drives periodic polling. Implementations define `process_event/0` and `interval_ms/0`.
- `B3StockEvent` — fetches all B3 stocks from `brapi.dev` every 6 hours and upserts into `stocks`.
- `B3TickEvent` — fetches daily OHLCV candles from Yahoo Finance every hour and upserts into `tickers`. Uses `.SA` suffix for B3 symbols.

**Scanner** (`lib/inferenzbox/scanner.ex`) — slides a window of N candles over a stock's ticker history and returns every sequence matching a setup's `candle_types` and `setup_rules`. Pure data logic, no side effects.

**Schemas** (`lib/inferenzbox/schemas/`) — Ecto schemas using UUIDs (`binary_id`). All schemas `use Inferenzbox.Schema` which sets `@primary_key {:id, :binary_id, autogenerate: true}`. Key schemas:
- `SetupSchema` — a named candlestick pattern with `candles_count` and an ordered `candle_types` array (`alta`/`baixa`/`neutro`)
- `SetupRuleSchema` — a comparison rule between two candle positions/values with an operator (`gt`/`lt`/`eq`) and optional percentage offset
- `StockSchema` — B3-listed company with symbol, sector, share type
- `TickerSchema` — daily OHLCV candle row for a stock

**Queries** (`lib/inferenzbox/queries/`) — thin Ecto query modules, one per schema.

**LiveViews** (`lib/inferenzbox_web/live/`):
- `MarketLive.Index` — market overview
- `ScannerLive.Index` — run the scanner against a setup
- `SetupLive.Index / Form / Rules` — CRUD for setups and their rules

### Key conventions

- All LiveView templates open with `<Layouts.app flash={@flash} ...>` (Phoenix 1.8 requirement)
- HTTP requests: use `Req` only — never `:httpoison`, `:tesla`, or `:httpc`
- Icons: use `<.icon name="hero-x-mark" />` from `core_components.ex` — never `Heroicons` modules
- Forms: always use `to_form/2` + `<.form for={@form}>` + `<.input field={@form[:field]}>` — never pass a raw changeset to a template
- Candle direction labels are in Portuguese: `"alta"` (bullish), `"baixa"` (bearish), `"neutro"` (doji/neutral)
- Scanner rule operators: `"gt"` (greater than), `"lt"` (less than), `"eq"` (approximately equal, within 0.5%)

### Project-specific Phoenix/Elixir rules (from AGENTS.md)

- **Layouts**: always wrap LiveView content with `<Layouts.app flash={@flash} ...>`
- **Tailwind v4**: no `tailwind.config.js`; CSS uses `@import "tailwindcss" source(none)` — never `@apply`
- **Collections in LiveViews**: always use `stream/3` for lists, never assign plain lists to the socket
- **Ecto migrations**: always use `mix ecto.gen.migration` to get correct timestamps
- **Tests**: use `start_supervised!/1` for processes; avoid `Process.sleep/1`; use `Process.monitor/1` + `assert_receive` to wait for process termination
