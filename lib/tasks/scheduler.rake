desc "Clear court dates and report information when date has passed, run by heroku scheduler"
task clear_passed_dates: :wait_for_database do
  puts "Checking case due dates..."

  CasaOrg.find_each do |casa_org|
    Time.use_zone(Time.find_zone!(casa_org.time_zone)) do
      casa_org.casa_cases.due_date_passed.includes(:court_dates, :casa_org).find_each do |cc|
        cc.clear_court_dates
      end
    end
  end

  puts "done."
end
