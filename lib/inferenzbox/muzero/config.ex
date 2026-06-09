defmodule Inferenzbox.Muzero.Config do
  defstruct [
    :n_channels,
    :window,
    latent_dim:  64,
    hidden:      128,
    action_size: 3,
    k_unroll:    5,
    gamma:       0.997
  ]

  def from_env(env, opts \\ []) do
    struct(%Inferenzbox.Muzero.Config{n_channels: env.n_channels, window: env.window}, opts)
  end
end
