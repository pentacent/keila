# This file is responsible for configuring your application
# and its dependencies with the aid of the Mix.Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :keila, ecto_repos: [Keila.Repo]

config :keila, KeilaWeb.ContactsCsvExport, chunk_size: 100

# Configures the endpoint
config :keila, KeilaWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  secret_key_base: "ipC9dsQLUBKuLmcrKzqB3m1M/Sw/53FcA1xQd1yUKdTSqjlBqL729evTWqqwd6zT",
  render_errors: [
    formats: [html: KeilaWeb.ErrorView, json: KeilaWeb.ErrorView],
    layout: false
  ],
  pubsub_server: Keila.PubSub,
  live_view: [signing_salt: "kH+cT7XL"]

# Configures the public URL
config :keila, :public_url,
  scheme: nil,
  host: nil,
  port: nil,
  path: nil

# Configure file uploads and serving of files
config :keila, Keila.Files, adapter: Keila.Files.StorageAdapters.Local

config :keila, Keila.Files.StorageAdapters.Local,
  serve: true,
  dir: "./uploads"

config :esbuild,
  version: "0.17.11",
  default: [
    args: ~w(js/app.js --bundle --target=es2016 --outdir=../priv/static/js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../deps", __DIR__)}
  ]

config :tailwind,
  version: "3.4.10",
  default: [
    args: ~w(
       --config=tailwind.config.js
       --input=css/app.scss
       --output=../priv/static/css/app.css
     ),
    cd: Path.expand("../assets", __DIR__)
  ]

config :keila, Keila.Id,
  alphabet: "abcdefghijkmnopqrstuvwxyz23456789ABCDEFGHJKLMNPQRSTUVWXYZ",
  min_len: 8

config :keila, Keila.Mailings,
  # Minimum offset in seconds between current time and allowed scheduling time
  min_campaign_schedule_offset: 300,
  # Set Precedence: Bulk header
  enable_precedence_header: true,
  # Message bodies are retained for 30 days by default
  message_retention_days: 30

config :keila, Keila.Contacts,
  # Unconfirmed double opt-in requests are retained for 30 days by default
  double_opt_in_retention_days: 30

config :keila, Keila.Contacts.DoubleOptInLimiter,
  # Maximum number of double opt-in messages sent to an email address per form
  max_messages_per_email_and_form: 2,
  # Maximum number of forms with unconfirmed double opt-in requests for an
  # email address
  max_forms_per_email: 3

config :keila, Keila.Mailings.SenderAdapters,
  adapters: [
    Keila.Mailings.SenderAdapters.SMTP,
    Keila.Mailings.SenderAdapters.AhaSend,
    Keila.Mailings.SenderAdapters.Mailgun,
    Keila.Mailings.SenderAdapters.Postmark,
    Keila.Mailings.SenderAdapters.Sendgrid,
    Keila.Mailings.SenderAdapters.SES
  ],
  shared_adapters: [
    Keila.Mailings.SenderAdapters.Shared.SES
  ]

config :keila, Keila.Accounts,
  # Disable sending quotas by default
  credits_enabled: false

config :keila, Keila.Auth, event_retention_days: 90

# Staging configuration for hCaptcha or FriendlyCaptcha
config :keila, KeilaWeb.Captcha,
  secret_key: "0x0000000000000000000000000000000000000000",
  site_key: "10000000-ffff-ffff-ffff-000000000001",
  url: "https://hcaptcha.com/siteverify",
  provider: :hcaptcha

# Configures Elixir's Logger
config :logger, :console,
  format: "$dateT$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

config :keila, Oban,
  queues: [
    mailer: 100,
    system_mailer: 5,
    campaign_renderer: 2,
    campaign_scheduler: 1,
    system: 1
  ],
  repo: Keila.Repo,
  plugins: [
    {Oban.Pruner, max_age: 1800},
    {Oban.Lifeline, rescue_after: :timer.minutes(10)},
    {Oban.Cron,
     crontab: [
       {"* * * * *", Keila.Mailings.DeliverScheduledCampaignsWorker},
       {"* * * * *", Keila.Mailings.CampaignRenderRescueWorker},
       {"1 0 * * *", Keila.Instance.UpdateCronWorker},
       {"0 0 * * *", Keila.Mailings.MessagePruner},
       {"15 0 * * *", Keila.Auth.EventPruner},
       {"30 0 * * *", Keila.Contacts.FormParamsPruner}
     ]}
  ]

# Use Timezone database
config :elixir, :time_zone_database, Tz.TimeZoneDatabase

# Add tsv MIME type
config :mime, :types, %{
  "text/tab-separated-values" => ["tsv"]
}

# Configure locales
config :keila, KeilaWeb.Gettext,
  default_locale: "en",
  locales: ["de", "en", "es", "fr", "hu", "it", "bg", "pt_BR", "sv"]

config :ex_cldr,
  default_backend: Keila.Cldr

config(:keila, Keila.Auth.Emails, from_email: "keila@localhost")

config :swoosh, :api_client, Swoosh.ApiClient.Req

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"

if System.get_env("KEILA_CLOUD") in ["1", "true", "TRUE"] do
  import_config "../extra/keila_cloud/config/cloud_config.exs"
end
