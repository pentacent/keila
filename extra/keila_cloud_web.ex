require Keila

Keila.if_cloud do
  defmodule KeilaCloudWeb do
    def view do
      quote do
        use Phoenix.View,
          root: "extra/keila_cloud_web/templates",
          namespace: KeilaWeb

        unquote(KeilaWeb.html_helpers())
      end
    end

    defmacro __using__(which) when is_atom(which) do
      apply(__MODULE__, which, [])
    end
  end
end
