class AddDateOnlyColumns < ActiveRecord::Migration[8.1]
  def change
    add_column :court_dates, :date_on, :date
    add_column :court_dates, :court_report_due_on, :date
    add_column :learning_hours, :occurred_on, :date
    add_column :case_contacts, :occurred_on, :date
    add_column :other_duties, :occurred_on, :date
  end
end
