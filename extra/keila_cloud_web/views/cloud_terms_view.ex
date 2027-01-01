require Keila

Keila.if_cloud do
  defmodule KeilaWeb.CloudTermsView do
    use KeilaCloudWeb, :view

    # attr :title, :string, required: true
    # attr :urls, KeilaCloud.Terms.DocumentUrls, required: true

    def document(assigns) do
      ~H"""
      <div>
        <h3 class="mb-2 text-sm font-bold">{@title}</h3>
        <div class="flex gap-4">
          <.document_button href={@urls.en} label="English" />
          <.document_button href={@urls.de} label="Deutsch" />
        </div>
      </div>
      """
    end

    # attr :href, :string, required: true
    # attr :label, :string, required: true

    defp document_button(assigns) do
      ~H"""
      <a
        href={@href}
        target="_blank"
        rel="noopener"
        class="button button--small button--muted hover:!ring-gray-300"
      >
        {render_icon(:document_download)} {@label}
      </a>
      """
    end

    # attr :version, KeilaCloud.Terms.Version, required: true
    # attr :status, :atom, required: true, values: [:pending, :accepted]

    def version_row(assigns) do
      ~H"""
      <tr class="border-t border-gray-700">
        <td class="p-4 align-top whitespace-nowrap">{Date.to_iso8601(@version.date)}</td>
        <td class="p-4 align-top">
          <%= case @status do %>
            <% :pending -> %>
              <.form for={%{}} action={~p"/account/terms"} method="post">
                <input type="hidden" name="version" value={@version.date} />
                <button type="submit" class="button button--cta">
                  {dgettext("cloud", "Accept")}
                </button>
              </.form>
              <p class="mt-2 text-sm text-gray-400">
                {dgettext(
                  "cloud",
                  "By accepting, you confirm that you are authorized to do so on behalf of the account holder."
                )}
              </p>
            <% :accepted -> %>
              <span class="inline-flex items-center gap-2 whitespace-nowrap">
                <span class="h-2 w-2 rounded-full bg-emerald-500"></span>
                {dgettext("cloud", "Accepted")}
              </span>
          <% end %>
        </td>
        <td class="p-4 pl-8 align-top whitespace-nowrap">
          <div class="flex flex-col gap-4">
            <.document title={dgettext("cloud", "Terms of Service")} urls={@version.terms} />
            <.document title={dgettext("cloud", "Privacy Policy")} urls={@version.privacy_policy} />
          </div>
        </td>
        <td class="p-4 pl-8 align-top whitespace-nowrap">
          <div class="flex flex-col gap-4">
            <.document title={dgettext("cloud", "Data Processing Agreement")} urls={@version.dpa} />
            <.document
              title={dgettext("cloud", "Technical and Organizational Measures")}
              urls={@version.tom}
            />
            <.document title={dgettext("cloud", "Subprocessors")} urls={@version.subprocessors} />
          </div>
        </td>
      </tr>
      """
    end
  end
end
