defmodule InferenzboxWeb.PageController do
  use InferenzboxWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
