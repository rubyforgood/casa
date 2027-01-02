require "rails_helper"
require "rake"

RSpec.describe "after_party:backfill_missing_slugs" do
  subject(:run_task) { Rake::Task["after_party:backfill_missing_slugs"].execute }

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("after_party:backfill_missing_slugs")
    allow($stdout).to receive(:puts)
  end

  it "fills missing organization slugs without reusing one" do
    taken = create(:casa_org, name: "Pima CASA")
    nil_slug = create(:casa_org, name: "Pima-CASA")
    blank_slug = create(:casa_org, name: "Pinal CASA")
    nil_slug.update_columns(slug: nil)
    blank_slug.update_columns(slug: "")

    run_task

    expect([taken, nil_slug, blank_slug].map { |org| org.reload.slug })
      .to eq(["pima-casa", "pima-casa-2", "pinal-casa"])
  end

  it "fills missing case slugs and keeps existing ones" do
    org = create(:casa_org)
    nil_slug = create(:casa_case, casa_org: org, case_number: "CINA-1")
    blank_slug = create(:casa_case, casa_org: org, case_number: "CINA-2")
    kept = create(:casa_case, casa_org: org, case_number: "CINA-3")
    nil_slug.update_columns(slug: nil)
    blank_slug.update_columns(slug: "")
    kept.update_columns(slug: "kept-slug")

    run_task

    expect([nil_slug, blank_slug, kept].map { |casa_case| casa_case.reload.slug })
      .to eq(["cina-1", "cina-2", "kept-slug"])
  end
end
