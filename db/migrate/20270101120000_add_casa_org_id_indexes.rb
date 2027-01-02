class AddCasaOrgIdIndexes < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  TABLES = %i[
    banners
    case_groups
    contact_topics
    contact_type_groups
    hearing_types
    judges
    languages
    learning_hour_topics
    learning_hour_types
    mileage_rates
    placement_types
    sent_emails
  ]

  def change
    TABLES.each do |table|
      add_index table, :casa_org_id, algorithm: :concurrently, if_not_exists: true
    end
  end
end
