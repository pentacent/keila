require Keila

Keila.if_cloud do
  defmodule KeilaCloud.Accounts.Account do
    import Ecto.Changeset

    alias KeilaCloud.Billing.Plan
    alias KeilaCloud.Mailings.SendWithKeila.AccountSettings, as: SendWithKeilaSettings
    alias KeilaCloud.Partners.PartnerSettings

    defmacro __using__(_opts) do
      quote do
        embeds_one(:contact_data, KeilaCloud.Accounts.Account.ContactData)

        embeds_one(
          :onboarding_review_data,
          KeilaCloud.Accounts.Account.OnboardingReviewData
        )

        embeds_one(:cloud_data, KeilaCloud.Accounts.Account.CloudData)

        embeds_one(:partner_settings, KeilaCloud.Partners.PartnerSettings, on_replace: :update)

        embeds_one(:custom_plan, KeilaCloud.Billing.Plan, on_replace: :delete)

        embeds_one(
          :swk_settings,
          KeilaCloud.Mailings.SendWithKeila.AccountSettings,
          on_replace: :update
        )

        field :is_partner, :boolean, default: false

        field :accepted_terms_version, :date

        field :status, Ecto.Enum,
          values: [
            default: 0,
            active: 1,
            suspended: -1,
            onboarding_required: 10,
            under_review: 11
          ]
      end
    end

    def is_partner_changeset(account, is_partner?) do
      cast(account, %{is_partner: is_partner?}, [:is_partner])
    end

    def partner_settings_changeset(account, params) do
      settings = account.partner_settings || %PartnerSettings{}
      change(account, %{partner_settings: PartnerSettings.changeset(settings, params)})
    end

    def custom_plan_changeset(account, params) do
      custom_plan = account.custom_plan || %Plan{}
      change(account, %{custom_plan: Plan.changeset(custom_plan, params)})
    end

    def delete_custom_plan_changeset(account) do
      change(account, %{custom_plan: nil})
    end

    def swk_settings_changeset(account, params) do
      settings = account.swk_settings || %SendWithKeilaSettings{}
      change(account, %{swk_settings: SendWithKeilaSettings.changeset(settings, params)})
    end
  end
end
