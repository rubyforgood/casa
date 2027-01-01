# frozen_string_literal: true

RSpec.shared_examples "a CSV export without per-row queries" do
  def export_query_count(org, rows:)
    org.reload # Clear any associations cached by a previous export.
    count = 0
    counter = lambda do |*, payload|
      count += 1 if payload[:name] != "SCHEMA" && payload[:sql].match?(/\A\s*SELECT/i)
    end

    csv = ActiveRecord::Base.uncached do
      ActiveSupport::Notifications.subscribed(counter, "sql.active_record") { export_csv(org) }
    end

    expect(CSV.parse(csv, headers: true).size).to eq(rows)
    count
  end

  it "uses the same number of queries for one row and four rows" do
    org = create(:casa_org)
    create_export_row(org)
    single_row_queries = export_query_count(org, rows: 1)
    expect(single_row_queries).to be_positive

    3.times { create_export_row(org) }
    expect(export_query_count(org, rows: 4)).to eq(single_row_queries)
  end
end
