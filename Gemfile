source "https://rubygems.org"

# Bundle edge Rails instead: gem "rails", github: "rails/rails", branch: "master"
gem "rails", "~> 8.1.3"
# The modern asset pipeline for Rails [https://github.com/rails/propshaft]
gem "propshaft"
# Tailwind CSS for styling [https://github.com/rails/tailwindcss-rails]
gem "tailwindcss-rails"
# Use postgresql as the database for Active Record
gem "pg", "~> 1.1"
# Use the Puma web server [https://github.com/puma/puma]
gem "puma", ">= 5.0"
# Use JavaScript with ESM import maps [https://github.com/rails/importmap-rails]
gem "importmap-rails"
# Hotwire's SPA-like page accelerator [https://turbo.hotwired.dev]
gem "turbo-rails"
# Hotwire's modest JavaScript framework [https://stimulus.hotwired.dev]
gem "stimulus-rails"
# Build JSON APIs with ease [https://github.com/rails/jbuilder]
gem "jbuilder"
# Parse Bible XML files (USFX, OSIS, Zefania) [https://github.com/seven1m/bible_parser]
gem "bible_parser", "~> 1.1.3"
# Parse Bible reference strings [https://github.com/seven1m/bible_ref]
gem "bible_ref"
# GraphQL API [https://graphql-ruby.org]
gem "graphql", "~> 2.5"
# CORS support for GraphQL API [https://github.com/cyu/rack-cors]
gem "rack-cors"
# Rate limiting middleware [https://github.com/rack/rack-attack]
gem "rack-attack"
# pgvector integration for ActiveRecord [https://github.com/ankane/neighbor]
gem "neighbor"
# LLM client for embeddings, chat, etc. [https://github.com/crmne/ruby_llm]
gem "ruby_llm"
# Official Unsplash API client (fork; the released 3.x gem excludes Ruby 4), used by the backgroundImages proxy [https://github.com/unsplash/unsplash_rb]
gem "unsplash", github: "lporras/unsplash_rb", branch: "master"
# Resend email delivery [https://resend.com/docs/send-with-ruby-on-rails]
gem "resend"
# Admin panel [https://activeadmin.info]
gem "activeadmin"
gem "activeadmin_assets"
gem "devise"
# SEO: meta tags management [https://github.com/kpumuk/meta-tags]
gem "meta-tags", "~> 2.22"
# SEO: sitemap generation [https://github.com/kjvarga/sitemap_generator]
gem "sitemap_generator", "~> 6.3"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: %i[ windows jruby ]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cache"
gem "solid_queue"
gem "solid_cable"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
gem "kamal", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

# Use Active Storage variants [https://guides.rubyonrails.org/active_storage_overview.html#transforming-images]
gem "image_processing", "~> 2.0", ">= 2.0.3"
gem "ruby-vips", require: false

group :development, :test do
  # Load .env file into ENV [https://github.com/bkeepers/dotenv]
  gem "dotenv-rails"

  # See https://guides.rubyonrails.org/debugging_rails_applications.html#debugging-with-the-debug-gem
  gem "debug", platforms: %i[ mri windows ], require: "debug/prelude"

  # Audits gems for known security defects (use config/bundler-audit.yml to ignore issues)
  gem "bundler-audit", require: false

  # Static analysis for security vulnerabilities [https://brakemanscanner.org/]
  gem "brakeman", require: false

  # Omakase Ruby styling [https://github.com/rails/rubocop-rails-omakase/]
  gem "rubocop-rails-omakase", require: false
end

group :development do
  # Use console on exceptions pages [https://github.com/rails/web-console]
  gem "web-console"
  # GraphQL IDE [https://github.com/rmosolgo/graphiql-rails]
  gem "graphiql-rails"
  # Preview emails in the browser [https://github.com/ryanb/letter_opener]
  gem "letter_opener"
end

group :test do
  # Use system testing [https://guides.rubyonrails.org/testing.html#system-testing]
  gem "capybara"
  gem "selenium-webdriver"
  # Code coverage [https://github.com/simplecov-ruby/simplecov]
  gem "simplecov", require: false
  # Stub outbound HTTP (Unsplash) [https://github.com/bblimke/webmock]
  gem "webmock"
end

gem "rspec-rails", "~> 8.0", groups: [ :development, :test ]
gem "factory_bot_rails", "~> 6.4", groups: [ :development, :test ]

# Offline translation packages: writes the downloadable SQLite files (not the app database)
gem "sqlite3", ">= 2.1"
# Uploads offline packages to Cloudflare R2 (S3-compatible)
gem "aws-sdk-s3", require: false
