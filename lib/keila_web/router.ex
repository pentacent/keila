defmodule KeilaWeb.Router do
  require Keila
  use KeilaWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, {KeilaWeb.LayoutView, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug KeilaWeb.Meta.Plug
    plug KeilaWeb.AuthSession.Plug
    plug KeilaWeb.PutLocalePlug
    plug KeilaWeb.InstanceInfoPlug
  end

  # Non-authenticated Routes
  scope "/", KeilaWeb do
    pipe_through :browser

    get "/verify-sender/:token", SenderController, :verify_from_token
    get "/verify-sender/c/:token", SenderController, :cancel_verification_from_token
  end

  scope "/" do
    pipe_through :browser

    get "/api", KeilaWeb.ApiDocsController, :show
  end

  # Unauthenticated Routes
  scope "/", KeilaWeb do
    pipe_through [:browser, KeilaWeb.AuthSession.RequireNoAuthPlug]

    get "/auth/login", AuthController, :login
    post "/auth/login", AuthController, :post_login
    get "/auth/register", AuthController, :register
    post "/auth/register", AuthController, :post_register
    get "/auth/activate/:token", AuthController, :activate
    get "/auth/reset", AuthController, :reset
    post "/auth/reset", AuthController, :post_reset
    get "/auth/reset/:token", AuthController, :reset_change_password
    post "/auth/reset/:token", AuthController, :post_reset_change_password
  end

  pipeline :activation_not_required do
    plug KeilaWeb.AuthSession.RequireAuthPlug, allow_not_activated: true
  end

  pipeline :require_cloud_terms_acceptance do
    Keila.if_cloud do
      plug KeilaCloudWeb.RequireTermsAcceptancePlug
    end
  end

  # Authenticated Routes without activation requirement
  scope "/", KeilaWeb do
    pipe_through [:browser, :activation_not_required]

    get "/auth/activate", AuthController, :activate_required
    post "/auth/activate", AuthController, :post_activate_resend
  end

  # Authenticated Routes without a Project context that don't require Cloud ToS acceptance
  scope "/", KeilaWeb do
    pipe_through [:browser, KeilaWeb.AuthSession.RequireAuthPlug]

    get "/auth/logout", AuthController, :logout

    get "/account", AccountController, :edit
    put "/account", AccountController, :post_edit

    Keila.if_cloud do
      get "/account/terms", CloudTermsController, :index
      post "/account/terms", CloudTermsController, :accept
      post "/account/terms/dismiss", CloudTermsController, :dismiss

      delete "/account/subscription", CloudAccountController, :delete_subscription
      get "/account/billing", CloudBillingController, :index
    end
  end

  # Authenticated Routes without a Project context
  scope "/", KeilaWeb do
    pipe_through [:browser, KeilaWeb.AuthSession.RequireAuthPlug, :require_cloud_terms_acceptance]

    Keila.if_cloud do
      get "/account/onboarding", CloudAccountController, :onboarding
      get "/account/await-subscription", CloudAccountController, :await_subscription
    end

    get "/", ProjectController, :index
    get "/projects/new", ProjectController, :new
    post "/projects/new", ProjectController, :post_new

    get "/admin/users", UserAdminController, :index
    get "/admin/users/new", UserAdminController, :new
    post "/admin/users", UserAdminController, :create
    delete "/admin/users", UserAdminController, :delete
    post "/admin/users/:id/impersonate", UserAdminController, :impersonate
    get "/admin/users/:id/credits", UserAdminController, :show_credits
    post "/admin/users/:id/credits", UserAdminController, :create_credits

    Keila.if_cloud do
      get "/admin/users/:id/status", CloudAdminController, :show_user_account_status
      post "/admin/users/:id/status", CloudAdminController, :update_user_account_status
      post "/admin/users/:id/partner", CloudAdminController, :update_user_partner_mode
      post "/admin/users/:id/custom-plan", CloudAdminController, :update_user_custom_plan
      delete "/admin/users/:id/custom-plan", CloudAdminController, :delete_user_custom_plan

      get "/partner", CloudPartnerController, :index
      get "/partner/new", CloudPartnerController, :new
      post "/partner", CloudPartnerController, :create
      get "/partner/users/:id/login", CloudPartnerController, :login_as
      post "/partner/users/:id/password", CloudPartnerController, :update_password
      get "/partner/accounts/:id/credits", CloudPartnerController, :show_credits
      post "/partner/accounts/:id/credits", CloudPartnerController, :create_credits

      post "/partner/accounts/:id/allocation",
           CloudPartnerController,
           :update_credit_allocation
    end

    resources "/admin/shared-senders", SharedSenderAdminController
    get "/admin/shared-senders/:id/delete", SharedSenderAdminController, :delete_confirmation

    get "/admin/instance", InstanceAdminController, :show
  end

  # Authenticated Routes within a Project context
  scope "/", KeilaWeb do
    pipe_through [
      :browser,
      KeilaWeb.AuthSession.RequireAuthPlug,
      :require_cloud_terms_acceptance,
      KeilaWeb.ProjectPlug
    ]

    get "/projects/:project_id", ProjectController, :show
    get "/projects/:project_id/edit", ProjectController, :edit
    put "/projects/:project_id/edit", ProjectController, :post_edit
    get "/projects/:project_id/delete", ProjectController, :delete
    put "/projects/:project_id/delete", ProjectController, :post_delete

    resources "/projects/:project_id/senders", SenderController,
      only: [:index, :new, :edit, :delete]

    get "/projects/:project_id/senders/:id/delete", SenderController, :delete_confirmation

    get "/projects/:project_id/contacts", ContactController, :index
    get "/projects/:project_id/contacts/unsubscribed", ContactController, :index_unsubscribed
    get "/projects/:project_id/contacts/unreachable", ContactController, :index_unreachable
    get "/projects/:project_id/contacts/new", ContactController, :new
    post "/projects/:project_id/contacts/new", ContactController, :post_new
    get "/projects/:project_id/contacts/import", ContactController, :import
    get "/projects/:project_id/contacts/export", ContactController, :export
    get "/projects/:project_id/contacts/:id", ContactController, :edit
    put "/projects/:project_id/contacts/:id", ContactController, :post_edit
    delete "/projects/:project_id/contacts", ContactController, :delete

    get "/projects/:project_id/forms", FormController, :index
    get "/projects/:project_id/forms/new", FormController, :new
    get "/projects/:project_id/forms/:id", FormController, :edit
    delete "/projects/:project_id/forms", FormController, :delete

    get "/projects/:project_id/templates", TemplateController, :index
    get "/projects/:project_id/templates/new", TemplateController, :new
    post "/projects/:project_id/templates/new", TemplateController, :post_new
    get "/projects/:project_id/templates/:id", TemplateController, :edit
    get "/projects/:project_id/templates/:id/clone", TemplateController, :clone
    post "/projects/:project_id/templates/:id/clone", TemplateController, :post_clone
    get "/projects/:project_id/templates/:id/preview", TemplateController, :preview
    delete "/projects/:project_id/templates", TemplateController, :delete

    get "/projects/:project_id/segments", SegmentController, :index
    get "/projects/:project_id/segments/new", SegmentController, :new
    post "/projects/:project_id/segments", SegmentController, :create
    get "/projects/:project_id/segments/:id", SegmentController, :edit
    get "/projects/:project_id/segments/:id/contacts_export", SegmentController, :contacts_export
    delete "/projects/:project_id/segments", SegmentController, :delete

    get "/projects/:project_id/campaigns", CampaignController, :index
    get "/projects/:project_id/campaigns/scheduled", CampaignController, :index_scheduled
    get "/projects/:project_id/campaigns/sent", CampaignController, :index_sent
    get "/projects/:project_id/campaigns/new", CampaignController, :new
    post "/projects/:project_id/campaigns/new", CampaignController, :post_new
    get "/projects/:project_id/campaigns/:id", CampaignController, :edit
    get "/projects/:project_id/campaigns/:id/stats", CampaignController, :stats
    get "/projects/:project_id/campaigns/:id/view", CampaignController, :view
    get "/projects/:project_id/campaigns/:id/preview", CampaignController, :preview
    get "/projects/:project_id/campaigns/:id/share", CampaignController, :share
    post "/projects/:project_id/campaigns/:id/share", CampaignController, :post_share
    get "/projects/:project_id/campaigns/:id/clone", CampaignController, :clone
    post "/projects/:project_id/campaigns/:id/clone", CampaignController, :post_clone
    delete "/projects/:project_id/campaigns", CampaignController, :delete

    resources "/projects/:project_id/api_keys", ApiKeyController,
      only: [:index, :create, :new, :delete]
  end

  # Public Routes
  pipeline :browser_embeddable do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, {KeilaWeb.PublicFormLayoutView, :root}
    plug :put_layout, false
    plug :put_secure_browser_headers, %{"content-security-policy" => "frame-ancestors *"}
    plug KeilaWeb.Meta.Plug
    plug KeilaWeb.PutLocalePlug
  end

  scope "/", KeilaWeb do
    pipe_through [:browser_embeddable]

    get "/forms/:id", PublicFormController, :show
    post "/forms/:id", PublicFormController, :submit
    get "/unsubscribe/:project_id/:message_id/:hmac", PublicFormController, :unsubscribe
    post "/unsubscribe/:project_id/:message_id/:hmac", PublicFormController, :unsubscribe
    get "/double-opt-in/:form_id/:form_params_id/:hmac", PublicFormController, :double_opt_in
    post "/double-opt-in/:form_id/:form_params_id/:hmac", PublicFormController, :double_opt_in

    get "/double-opt-in/:form_id/:form_params_id/:hmac/cancel",
        PublicFormController,
        :cancel_double_opt_in

    post "/double-opt-in/:form_id/:form_params_id/:hmac/cancel",
         PublicFormController,
         :cancel_double_opt_in

    get "/r/:encoded_url/:message_id/:hmac", TrackingController, :track_open
    get "/c/:encoded_url/:message_id/:link_id/:hmac", TrackingController, :track_click

    get "/archive/:id", PublicCampaignController, :show
  end

  scope "/uploads", KeilaWeb do
    pipe_through :browser

    get "/:filename", LocalFileController, :serve
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  pipeline :open_api do
    plug OpenApiSpex.Plug.PutApiSpec, module: KeilaWeb.ApiSpec
  end

  scope "/api/v1" do
    pipe_through [:api, :open_api]
    get "/openapi", OpenApiSpex.Plug.RenderSpec, []
  end

  scope "/api/v1", KeilaWeb do
    pipe_through [:api, :open_api]

    resources "/contacts", ApiContactController, only: [:index, :show, :create, :update, :delete]
    patch "/contacts/:id/data", ApiContactController, :update_data
    post "/contacts/:id/data", ApiContactController, :replace_data

    resources "/campaigns", ApiCampaignController,
      only: [:index, :show, :create, :update, :delete]

    post "/campaigns/:id/actions/send", ApiCampaignController, :deliver
    post "/campaigns/:id/actions/schedule", ApiCampaignController, :schedule
    get "/campaigns/:id/stats", ApiCampaignController, :stats

    resources "/forms", ApiFormController, only: [:index, :show, :create, :update, :delete]
    post "/forms/:id/actions/submit", ApiFormController, :submit

    resources "/segments", ApiSegmentController, only: [:index, :show, :create, :update, :delete]

    resources "/templates", ApiTemplateController,
      only: [:index, :show, :create, :update, :delete]

    resources "/senders", ApiSenderController, only: [:index]

    post "/messages", ApiMessageController, :create
    post "/messages/actions/render", ApiMessageController, :render
  end

  # Webhooks
  scope "/api/webhooks", KeilaWeb do
    pipe_through :api

    post "/senders/ses", SESWebhookController, :webhook
    post "/senders/ahasend", AhaSendWebhookController, :webhook, as: :ahasend_webhook

    Keila.if_cloud do
      post "/paddle", CloudPaddleWebhookController, :webhook
    end
  end

  # Enables LiveDashboard only for development
  #
  # If you want to use the LiveDashboard in production, you should put
  # it behind authentication and allow only admins to access it.
  # If your application does not have an admins-only section yet,
  # you can use Plug.BasicAuth to set up some basic authentication
  # as long as you are also using SSL (which you should anyway).
  if Mix.env() in [:dev, :test] do
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser
      live_dashboard "/dashboard", metrics: KeilaWeb.Telemetry
      forward "/mailbox", Plug.Swoosh.MailboxPreview, base_path: "/dev/mailbox"
    end
  end
end
