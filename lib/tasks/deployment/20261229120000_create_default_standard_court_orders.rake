namespace :after_party do
  desc "Deployment task: create default standard court orders for every CASA org"
  task create_default_standard_court_orders: :environment do
    puts "Running deploy task 'create_default_standard_court_orders'"

    Deployment::CreateDefaultStandardCourtOrdersService.new.create_defaults

    AfterParty::TaskRecord
      .create version: AfterParty::TaskRecorder.new(__FILE__).timestamp
  end
end
