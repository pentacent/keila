require Keila

Keila.if_cloud do
  defmodule KeilaCloudWeb.Components.CloudRegistration do
    use Phoenix.Component
    use KeilaWeb.Gettext

    def cloud_registration(assigns) do
      assigns = assign(assigns, :version, KeilaCloud.Terms.get_current_version())

      ~H"""
      <div :if={@version} class="text-sm -mb-8 prose-a:underline">
        {dgettext_md(
          "cloud",
          "By signing up, you accept our [Terms of Service](%{terms_url}) and [Data Processing Agreement](%{dpa_url}). More on data protection in our [privacy policy](%{privacy_policy_url}).",
          %{
            terms_url: document_url(@version.terms),
            dpa_url: document_url(@version.dpa),
            privacy_policy_url: document_url(@version.privacy_policy)
          }
        )}
      </div>

      <input type="hidden" name="account[ref]" id="account_ref" />
      <input type="hidden" name="account[utm_source]" id="account_utm_source" />
      <input type="hidden" name="account[utm_campaign]" id="account_utm_campaign" />
      <script>
        (function() {
          const params = new URLSearchParams(window.location.search);
          ["ref", "utm_source", "utm_campaign"].forEach((key) => {
            const value = params.get(key)
            if (value) {
              document.getElementById("account_" + key).value = value
            }
          })
        })()
      </script>
      """
    end

    defp document_url(urls) do
      case Gettext.get_locale() do
        "de" -> urls.de
        _locale -> urls.en
      end
    end
  end
end
