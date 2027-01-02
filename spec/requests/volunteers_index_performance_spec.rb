require "rails_helper"

# Performance evidence for https://github.com/rubyforgood/casa/issues/7398
# (VolunteersController#index: one big datatable query).
#
# Measures the real endpoint (GET /volunteers, default request: active volunteers,
# sorted by display_name, page 1) against a seeded org with enough case_contacts for
# the LEFT JOIN subqueries (window function over case_contacts, contact/hours
# aggregates) to dominate the query cost.
#
# Every run prints a greppable `[volunteers-index-perf]` line with wall time, total
# SQL time, and the time spent in the datatable's own queries (COUNT(DISTINCT) and
# the joined SELECT). Run it before and after the fix and compare the lines:
#
#   bundle exec rspec spec/requests/volunteers_index_performance_spec.rb
# disable_prosopite: this spec renders the full index page to measure its SQL; the
# layout's own known N+1s (see spec/prosopite_todo.yml) are out of scope for the measurement.
RSpec.describe "volunteers index query performance", type: :request, disable_prosopite: true do
  let(:volunteer_count) { 400 }
  let(:contacts_per_volunteer) { 100 }
  let(:per_page) { 25 }
  let(:warmup_runs) { 1 }
  let(:measured_runs) { 3 }

  let!(:organization) { create(:casa_org) }
  let!(:admin) { create(:casa_admin, casa_org: organization) }

  before do
    volunteers = create_list(:volunteer, volunteer_count, casa_org: organization)
    now = Time.current

    casa_cases = volunteers.map do |volunteer|
      create(:casa_case, casa_org: organization,
        birth_month_year_youth: volunteer.id.even? ? CasaCase::TRANSITION_AGE.years.ago : 5.years.ago)
    end
    casa_case_by_volunteer = volunteers.zip(casa_cases).to_h { |v, c| [v.id, c.id] }

    CaseAssignment.insert_all(
      volunteers.map do |volunteer|
        {volunteer_id: volunteer.id, casa_case_id: casa_case_by_volunteer[volunteer.id],
         active: true, created_at: now, updated_at: now}
      end
    )

    # Enough case_contacts rows that the window-function subquery over case_contacts
    # is measurable, with occurred_at spread so the 14-day and 60-day windows both hit.
    contacts = volunteers.flat_map do |volunteer|
      (1..contacts_per_volunteer).map do |i|
        {creator_id: volunteer.id, casa_case_id: casa_case_by_volunteer[volunteer.id],
         contact_made: true, occurred_at: (i % 50).days.ago, duration_minutes: 45,
         created_at: now, updated_at: now}
      end
    end
    CaseContact.insert_all(contacts)
    # Bulk inserts leave planner statistics stale; production tables are analyzed by
    # autovacuum, so analyze here to measure with production-like plans.
    ActiveRecord::Base.connection.execute("ANALYZE users")
    ActiveRecord::Base.connection.execute("ANALYZE case_contacts")
    ActiveRecord::Base.connection.execute("ANALYZE case_assignments")
    ActiveRecord::Base.connection.execute("ANALYZE casa_cases")

    sign_in admin
  end

  # One GET /volunteers with per-query SQL durations captured, returning the
  # response plus a breakdown of where the SQL time went.
  def measure_index_request
    queries = []
    subscriber = ActiveSupport::Notifications.subscribe("sql.active_record") do |event|
      payload = event.payload
      next if payload[:name].to_s.match?(/SCHEMA|TRANSACTION/)
      next if payload[:sql].match?(/\A\s*(BEGIN|COMMIT|ROLLBACK)/i)

      queries << {sql: payload[:sql], ms: event.duration}
    end
    wall_ms = Benchmark.realtime { get volunteers_path } * 1000.0
    ActiveSupport::Notifications.unsubscribe(subscriber)

    datatable_queries = queries.select { |q| q[:sql].include?('FROM "users"') && q[:sql].include?("supervisor_volunteers") }
    {
      response: response,
      wall_ms: wall_ms,
      sql_total_ms: queries.sum { |q| q[:ms] },
      query_count: queries.size,
      datatable_ms: datatable_queries.sum { |q| q[:ms] },
      datatable_query_count: datatable_queries.size,
      count_ms: queries.select { |q| q[:sql].match?(/COUNT\(DISTINCT/i) }.sum { |q| q[:ms] },
      window_ms: queries.select { |q| q[:sql].include?("ROW_NUMBER") }.sum { |q| q[:ms] },
      datatable_sql: datatable_queries.map { |q| q[:sql] },
      datatable_detail: datatable_queries.map { |q| [q[:ms], q[:sql]] }
    }
  end

  it "measures the speed of the volunteers index queries" do
    warmup_runs.times { get volunteers_path }

    runs = Array.new(measured_runs) { measure_index_request }
    best = runs.min_by { |r| r[:wall_ms] }

    runs.each_with_index do |run, i|
      puts format(
        "[volunteers-index-perf] run=%d wall=%.1fms sql_total=%.1fms queries=%d datatable=%d queries/%.1fms count(distinct)=%.1fms window(ROW_NUMBER)=%.1fms",
        i, run[:wall_ms], run[:sql_total_ms], run[:query_count],
        run[:datatable_query_count], run[:datatable_ms], run[:count_ms], run[:window_ms]
      )
    end

    if ENV["DEBUG_PERF"]
      best[:datatable_detail].each_with_index do |(ms, sql), i|
        puts "[perf-sql #{i}] #{ms.round(2)}ms :: #{sql.gsub(/\s+/, " ")[0, 4000]}"
      end
    end

    expect(best[:response]).to have_http_status(:ok)
    # One page of volunteers is rendered (25 checkboxes in the desktop table).
    expect(best[:response].body.scan(/supervisor_volunteer_volunteer_ids_\d+/).size).to eq(per_page)
    # Sanity guard so a pathological regression fails loudly; the real evidence is
    # the printed timings above (compare before/after the fix in #7398).
    expect(best[:datatable_ms]).to be < 2000

    # Structural proof of the #7398 fix: the COUNT(DISTINCT users.id) for the Pagy bar
    # no longer joins the case_contacts subqueries, and the only query still computing
    # the ROW_NUMBER window function is restricted to the page's 25 volunteer ids.
    count_sql = best[:datatable_sql].select { |sql| sql.match?(/COUNT\(DISTINCT/i) }
    expect(count_sql.size).to eq(1)
    expect(count_sql.first).not_to include("ROW_NUMBER")
    expect(count_sql.first).not_to include("case_contacts")

    window_sql = best[:datatable_sql].select { |sql| sql.include?("ROW_NUMBER") }
    expect(window_sql.size).to eq(1)
    expect(window_sql.first).to match(/"case_contacts"\."creator_id" IN \(\d+(, \d+)*\)/)
    expect(window_sql.first.scan('"creator_id" IN (').size).to be >= 3 # all subqueries restricted
  end
end
