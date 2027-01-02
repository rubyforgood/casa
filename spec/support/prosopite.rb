# frozen_string_literal: true

return unless defined?(Prosopite)

require_relative "prosopite_todo"

# Test configuration — this file owns all Prosopite settings for the test env
Prosopite.enabled = true
# The around hook below decides what fails, so that the queries in prosopite_todo.yml can still be
# logged without failing the build.
Prosopite.raise = false
Prosopite.rails_logger = true
Prosopite.prosopite_logger = true

# Allowlist for known acceptable N+1 patterns (e.g., test matchers)
Prosopite.allow_stack_paths = [
  "shoulda/matchers/active_record/validate_uniqueness_of_matcher.rb",
  "shoulda/matchers/active_model/validate_presence_of_matcher.rb",
  "shoulda/matchers/active_model/validate_inclusion_of_matcher.rb",
  "shoulda/matchers/active_model/allow_value_matcher.rb",

  # Per-record validations and has_one initialisers. These run exactly one query per record
  # saved, by design -- eager loading cannot remove them, so any loop that saves N records will
  # always look like an N+1. Matched on method name rather than line number so they survive
  # edits to the surrounding file.
  "UserValidator#validate_uniqueness",
  "User#create_preference_set",
  "Api#initialize_api_credentials",

  # Operations that write one record at a time on purpose. Each iteration runs its own INSERT plus
  # the belongs_to presence checks for that row, so they read as an N+1 no matter how much is
  # preloaded -- there is no set of records to eager load. Listed here rather than wrapped in
  # Prosopite.pause so that test tooling stays out of the application code. Remove an entry if the
  # loop is ever reworked into a bulk insert.
  "app/lib/importers/",                                          # CSV import, row by row
  "generate_for_org!",                                           # default contact types/topics/hearing types on org creation
  "app/models/supervisor_volunteer.rb",                          # same-org validation, per assignment saved
  "SupervisorVolunteersController#assign_volunteer_to_supervisor",
  "SupervisorVolunteersController#unassign_volunteers_supervisor",
  "CaseContacts::FormController#create_additional_case_contacts", # one copied contact per selected case
  "BulkCourtDatesController#create_court_dates",                  # one court date per case in the group
  "config/initializers/sent_email_event.rb"                       # fires once per delivered email
]

# Every N+1 that Prosopite reports, from this thread or from the app server thread of a browser spec
PROSOPITE_FOUND = Queue.new
ActiveSupport::Notifications.subscribe("n_plus_one_queries.prosopite") do |*, notification|
  PROSOPITE_FOUND << notification
end

# Selenium specs serve requests on another thread, which the scan around the example does not see.
# Requests from rack_test and request specs are already in that scan, so this does nothing for them.
module ProsopiteServerScan
  def self.wrap(app)
    ->(env) { Prosopite.scan { app.call(env) } }
  end
end

RSpec.configure do |config|
  # Pause Prosopite during factory creation to prevent false positives from
  # per-record validations and callbacks (uniqueness checks, has_one
  # initialisers) firing once per created record.
  #
  # This patches FactoryBot::Syntax::Methods, which is the module RSpec includes
  # into example groups, so it covers `create` called from specs, `let` blocks
  # and factory callbacks alike. Patching FactoryBot::SyntaxRunner instead has
  # no effect on specs, which never go through that class.
  #
  # create_list/create_pair delegate to create, and Prosopite.pause restores the
  # previous scan state on exit, so the nesting is safe.
  config.before(:suite) do
    if defined?(FactoryBot)
      FactoryBot::Syntax::Methods.module_eval do
        alias_method :create_without_prosopite_pause, :create

        def create(...)
          if defined?(Prosopite) && Prosopite.enabled?
            Prosopite.pause { create_without_prosopite_pause(...) }
          else
            create_without_prosopite_pause(...)
          end
        end
      end
    end
  end

  known = ProsopiteTodo.load.to_h { |entry| [ProsopiteTodo.key(entry), true] }
  seen = {}

  config.before(:suite) do
    Capybara.app = ProsopiteServerScan.wrap(Capybara.app) if defined?(Capybara) && Capybara.app
  end

  config.after(:suite) do
    ProsopiteTodo.write(seen.values, "#{ProsopiteTodo::SEEN_DIR}/seen#{ENV["TEST_ENV_NUMBER"]}.yml")
  end

  config.around do |example|
    if example.metadata[:disable_prosopite]
      original_enabled = Prosopite.enabled?
      Prosopite.enabled = false
      begin
        example.run
      ensure
        Prosopite.enabled = original_enabled
      end
    else
      PROSOPITE_FOUND.clear
      Prosopite.scan { example.run }

      unknown = []
      until PROSOPITE_FOUND.empty?
        notification = PROSOPITE_FOUND.pop
        entry = ProsopiteTodo.entry_for(notification)
        next unless entry

        seen[ProsopiteTodo.key(entry)] = entry
        unknown << Prosopite.notification_message(notification) unless known.key?(ProsopiteTodo.key(entry))
      end

      raise Prosopite::NPlusOneQueriesError, unknown.join if unknown.any?
    end
  end
end
