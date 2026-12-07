require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Components.SubscriptionStatus do
    use Phoenix.Component
    use KeilaWeb.Gettext
    import Phoenix.HTML
    import KeilaWeb.IconHelper
    import KeilaWeb.DateTimeHelpers, only: [local_date_tag: 1]

    alias KeilaCloud.Billing
    alias KeilaWeb.Router.Helpers, as: Routes

    # attr :current_user, Keila.Auth.User, required: true
    # attr :account, Keila.Accounts.Account, required: true

    def subscription_status(assigns) do
      account_id = assigns.account.id
      subscription = Billing.get_account_subscription(account_id)
      plan = if subscription, do: Billing.get_plan(account_id, subscription.paddle_plan_id)
      custom_plan = Billing.get_custom_plan(account_id)

      subscription_expiry_date =
        with %{next_billed_on: %Date{} = date} <- subscription,
             :gt <- Date.compare(date, Date.utc_today()) do
          date
        else
          _ -> nil
        end

      assigns =
        assigns
        |> assign(:subscription, subscription)
        |> assign(:plans, Billing.get_plans())
        |> assign(:plan, plan)
        |> assign(:custom_plan, custom_plan)
        |> assign(:subscription_expiry_date, subscription_expiry_date)

      ~H"""
      <div class="rounded shadow p-8 mt-8 max-w-5xl mx-auto flex flex-col gap-4 bg-gray-900 text-gray-50">
        <h2 class="text-3xl font-bold">
          {dgettext("cloud", "Subscription")}
        </h2>

        <%= if @subscription do %>
          <%= case @subscription.status do %>
            <% :active -> %>
              <p class="flex gap-4 items-center">
                <span class="flex h-2 w-8 items-center text-emerald-500">
                  {render_icon(:check)}
                </span>
                {dgettext(
                  "cloud",
                  "You currently have an active subscription. Thanks for supporting Keila!"
                )}
              </p>
            <% :paused -> %>
              <p class="flex gap-4 items-center">
                <span class="flex h-2 w-8 items-center text-red-500">
                  {render_icon(:information_circle)}
                </span>
                {dgettext(
                  "cloud",
                  "Your subscription is currently suspended. Please update your payment method to continue using Keila."
                )}
              </p>
            <% :past_due -> %>
              <p class="flex gap-4 items-center">
                <span class="flex h-2 w-8 items-center text-red-500">
                  {render_icon(:information_circle)}
                </span>
                {dgettext(
                  "cloud",
                  "There was an error processing your payment. Please update your payment method to continue using Keila."
                )}
              </p>
            <% :deleted -> %>
              <p class="flex gap-4 items-center">
                <span class="flex h-2 w-8 items-center text-red-500">
                  {render_icon(:information_circle)}
                </span>
                {dgettext("cloud", "Your subscription has been cancelled.")}
              </p>
              <%= if @subscription_expiry_date do %>
                <p class="text-gray-300">
                  {dgettext("cloud", "You can continue using your subscription until:")}
                  {local_date_tag(@subscription_expiry_date)}.
                </p>
              <% end %>
              <form
                method="post"
                action={Routes.cloud_account_path(KeilaWeb.Endpoint, :delete_subscription)}
              >
                <input type="hidden" name="_method" value="delete" />
                <input type="hidden" name="_csrf_token" value={Plug.CSRFProtection.get_csrf_token()} />
                <button type="submit" class="button button--cta">
                  {dgettext("cloud", "Start new subscription")}
                </button>
              </form>
          <% end %>

          <%= if @subscription.status != :deleted do %>
            <div class="flex flex-row">
              <div class="text-center flex flex-col gap-4 items-center bg-gray-800 rounded">
                <.plan_card
                  plan={@plan}
                  account={@account}
                  current_user={@current_user}
                  subscription={@subscription}
                />
              </div>
            </div>
          <% end %>

          <%= if @subscription.paddle_subscription_id do %>
            <div class="flex justify-start">
              <a href={Routes.cloud_billing_path(KeilaWeb.Endpoint, :index)} class="button">
                {render_icon(:document_text)}
                {dgettext("cloud", "View invoices")}
              </a>
            </div>
          <% end %>
        <% else %>
          {dgettext("cloud", "Subscribe now and start sending emails!")}

          <%= if @custom_plan do %>
            <div class="flex flex-row my-8">
              <div class="text-center flex flex-col gap-4 items-center bg-gray-800 rounded">
                <.plan_card plan={@custom_plan} account={@account} current_user={@current_user} />
              </div>
            </div>
          <% else %>
            <div x-data="{annual: false}" class="my-8">
              <label class="flex gap-2 cursor-pointer items-center justify-center">
                <input type="checkbox" class="hidden" x-model="annual" />
                <div
                  class="relative h-6 w-11 rounded-full transition-colors"
                  x-bind:class="{ 'bg-gray-300': !annual, 'bg-emerald-600': annual }"
                >
                  <span
                    class="absolute left-0.5 top-0.5 h-5 w-5 rounded-full bg-white transition-transform"
                    x-bind:class="{ 'translate-x-full': annual }"
                  >
                  </span>
                </div>
                <span>{dgettext("cloud", "Subscribe for a year and get one month for free!")}</span>
              </label>

              <div x-show="annual" class="grid grid-cols-2 md:grid-cols-3 gap-8">
                <%= for plan <- @plans, plan.billing_interval == :year and plan.active? do %>
                  <.plan_card plan={plan} account={@account} current_user={@current_user} />
                <% end %>
              </div>

              <div x-show="!annual" class="grid grid-cols-2 md:grid-cols-3 gap-8">
                <%= for plan <- @plans, plan.billing_interval == :month and plan.active? do %>
                  <.plan_card plan={plan} account={@account} current_user={@current_user} />
                <% end %>
              </div>
            </div>
          <% end %>
        <% end %>
      </div>

      <script src="https://cdn.paddle.com/paddle/paddle.js">
      </script>
      <script>
        window.addEventListener('DOMContentLoaded', function() {
            const locale = document.documentElement.lang.replace('_', '-')

            document.querySelectorAll('[data-number]').forEach(element => {
            element.textContent = Number(element.dataset.number).toLocaleString(locale)
            })

            Paddle.Environment.set('<%= Application.get_env(:keila, KeilaCloud.Billing) |> Keyword.fetch!(:paddle_environment) %>')
            Paddle.Setup({
            vendor: <%= Application.get_env(:keila, KeilaCloud.Billing) |> Keyword.fetch!(:paddle_vendor) %>
            })

            const products = new Set()
            const elements = document.querySelectorAll('[data-product]')
            elements.forEach(element => {
            products.add(element.dataset.product)
            })

            const currencies = { '€': 'EUR', 'US$': 'USD', '$': 'USD', '£': 'GBP' }

            const formatPrice = (price, months) => {
            const symbol = price.replace(/[\d.,]/g, '').trim()
            const monthlyAmount = parseFloat(price.replace(/[^\d.]/g, '')) / months
            const currency = currencies[symbol]

            if (!currency) {
                return symbol + monthlyAmount.toLocaleString(locale, { minimumFractionDigits: 2, maximumFractionDigits: 2 })
            }

            return monthlyAmount.toLocaleString(locale, { style: 'currency', currency: currency })
            }

            products.forEach(product => {

            Paddle.Product.Prices(product, 1, (result) => {
                document.querySelectorAll(`.price[data-product="${product}"]`).forEach(element => {
                const price = element.classList.contains("price-gross") ? result.price.gross : result.price.net

                const months = element.classList.contains("price-year") ? 12 : 1

                element.textContent = formatPrice(price, months)
                })
                console.log(result)
            })
            })

        });
      </script>
      """
    end

    defp plan_card(assigns) do
      ~H"""
      <div class="p-4 text-center flex flex-col gap-4 items-center rounded-sm">
        <h3>
          <span class="text-2xl font-bold">
            {@plan.name}
          </span>

          <%= if @plan.billing_interval == :year do %>
            <span class="block text-xs -mt-1 mb-2">
              {dgettext("cloud", "billed annually")}
            </span>
          <% end %>

          <%= if @plan.billing_interval == :one_time do %>
            <span class="block -mt-1 text-sm text-emerald-100 font-bold">
              {raw(
                dgettext("cloud", "%{price} one time",
                  price:
                    ~s{<span class="price price-net price-#{@plan.billing_interval}" data-product="#{@plan.paddle_id}"></span>}
                )
              )}
            </span>
          <% else %>
            <span class="block -mt-1 text-sm text-emerald-100 font-bold">
              {raw(
                dgettext("cloud", "%{price} / month",
                  price:
                    ~s{<span class="price price-net price-#{@plan.billing_interval}" data-product="#{@plan.paddle_id}"></span>}
                )
              )}
            </span>
          <% end %>
          <span class="block text-xs text-emerald-300">
            {raw(
              dgettext("cloud", "(%{price} incl. tax)",
                price:
                  ~s{<span class="price price-gross price-#{@plan.billing_interval}" data-product="#{@plan.paddle_id}"></span>}
              )
            )}
          </span>
        </h3>
        <ul>
          <%= if @plan.billing_interval == :one_time do %>
            <li class="flex items-center gap-1">
              <span class="inline-flex w-4 h-4">{render_icon(:check)}</span>
              <span>
                {raw(
                  dgettext("cloud", "%{monthly_emails} emails",
                    monthly_emails:
                      ~s{<span data-number="#{@plan.monthly_credits}">#{@plan.monthly_credits}</span>}
                  )
                )}
              </span>
            </li>
            <li class="flex items-center gap-1">
              <span class="inline-flex w-4 h-4">{render_icon(:check)}</span>
              {dgettext("cloud", "valid for one year")}
            </li>
            <li class="flex items-center gap-1">
              <span class="inline-flex w-4 h-4">{render_icon(:check)}</span>
              {dgettext("cloud", "no subscription")}
            </li>
          <% else %>
            <li class="flex items-center gap-1">
              <span class="inline-flex w-4 h-4">{render_icon(:check)}</span>
              <span>
                {raw(
                  dgettext("cloud", "%{monthly_emails} emails/month",
                    monthly_emails:
                      ~s{<span data-number="#{@plan.monthly_credits}">#{@plan.monthly_credits}</span>}
                  )
                )}
              </span>
            </li>
          <% end %>
          <li class="flex items-center gap-1">
            <span class="inline-flex w-4 h-4">{render_icon(:check)}</span>
            {dgettext("cloud", "unlimited contacts")}
          </li>
        </ul>
        <%= if assigns[:subscription] && @subscription.paddle_plan_id == @plan.paddle_id do %>
          <div class="flex gap-4">
            <%= if @subscription.update_url do %>
              <a class="button" target="_blank" href={@subscription.update_url}>
                {dgettext("cloud", "Update payment method")}
              </a>
            <% end %>
            <%= if @subscription.cancel_url do %>
              <a class="button" target="_blank" href={@subscription.cancel_url}>
                {dgettext("cloud", "Cancel subscription")}
              </a>
            <% end %>
          </div>
        <% else %>
          <button
            class="paddle_button button button--large button--cta w-full block justify-center"
            data-product={@plan.paddle_id}
            data-email={@current_user.email}
            data-passthrough={Jason.encode!(%{"account_id" => @account.id})}
            data-theme="none"
            data-success={Routes.cloud_account_url(KeilaWeb.Endpoint, :await_subscription)}
          >
            {dgettext("cloud", "Get started")}
          </button>
        <% end %>
      </div>
      """
    end
  end
end
