# Backfills the new PostgreSQL `date` columns from their legacy `datetime` counterparts.
# Run after PR 1 is deployed across all application instances, and repeat until 0 eligible rows remain.
#
# Usage:
#   bundle exec rake backfill:date_only_columns
namespace :backfill do
  desc "Backfill date-only columns (date_on, court_report_due_on, occurred_on) in batches of 1,000"
  task date_only_columns: :environment do
    mappings = [
      {model: CourtDate, table: "court_dates", source: :date, target: :date_on},
      {model: CourtDate, table: "court_dates", source: :court_report_due_date, target: :court_report_due_on},
      {model: LearningHour, table: "learning_hours", source: :occurred_at, target: :occurred_on},
      {model: CaseContact, table: "case_contacts", source: :occurred_at, target: :occurred_on},
      {model: OtherDuty, table: "other_duties", source: :occurred_at, target: :occurred_on}
    ]

    # Pre-flight: detect any non-midnight values before writing anything.
    non_midnight = []
    mappings.each do |m|
      count = m[:model].unscoped.where("#{m[:source]} IS NOT NULL AND #{m[:source]}::time <> '00:00:00'").count
      non_midnight << "#{m[:table]}.#{m[:source]}: #{count}" if count.positive?
    end

    if non_midnight.any?
      msg = "Aborting backfill: non-midnight values detected:\n  - #{non_midnight.join("\n  - ")}"
      puts msg
      raise msg
    end

    batch_size = 1_000
    mappings.each do |m|
      total_updated = 0
      batch_num = 0
      scope = m[:model].unscoped.where.not(m[:source] => nil).where(m[:target] => nil)

      scope.in_batches(of: batch_size) do |relation|
        batch_num += 1
        updated = relation.update_all("#{m[:target]} = #{m[:source]}::date")
        total_updated += updated
        puts "[backfill:date_only_columns] #{m[:table]}.#{m[:target]} batch=#{batch_num} updated=#{updated} total=#{total_updated}"
      end

      puts "[backfill:date_only_columns] #{m[:table]}.#{m[:target]} complete total_updated=#{total_updated}"
    end
  end
end
