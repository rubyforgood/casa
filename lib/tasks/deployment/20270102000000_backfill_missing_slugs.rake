namespace :after_party do
  desc "Deployment task: backfill missing organization and case slugs"
  task backfill_missing_slugs: :environment do
    puts "Running deploy task 'backfill_missing_slugs'"

    # update_columns: a record that fails an unrelated validation still needs its slug
    orgs = CasaOrg.where(slug: [nil, ""]).order(:id)
    puts "  #{orgs.count} organization slug(s) to fill"
    orgs.each do |org|
      org.set_slug
      org.update_columns(slug: org.slug)
    end

    cases = CasaCase.where(slug: [nil, ""])
    puts "  #{cases.count} case slug(s) to fill"
    cases.find_each do |casa_case|
      casa_case.slug = nil
      casa_case.valid? # FriendlyId builds the slug before validation
      casa_case.update_columns(slug: casa_case.slug)
    end

    # Update task as completed.  If you remove the line below, the task will
    # run with every deploy (or every time you call after_party:run).
    AfterParty::TaskRecord
      .create version: AfterParty::TaskRecorder.new(__FILE__).timestamp
  end
end
