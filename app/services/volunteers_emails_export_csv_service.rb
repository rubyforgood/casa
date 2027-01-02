require "csv"

class VolunteersEmailsExportCsvService
  attr_reader :volunteers

  def initialize(casa_org)
    @volunteers = Volunteer.active.in_organization(casa_org).preload(:casa_cases)
  end

  def call
    CSV.generate(headers: true) do |csv|
      csv << full_data.keys.map(&:to_s).map(&:titleize)
      @volunteers.each do |volunteer|
        csv << full_data(volunteer).values
      end
    end
  end

  private

  def full_data(volunteer = nil)
    active_casa_cases = volunteer&.casa_cases&.filter_map do |casa_case|
      [casa_case.case_number, casa_case.in_transition_age?] if casa_case.active?
    end.to_h
    old_emails = volunteer&.old_emails? ? volunteer.old_emails.join(", ") : "No Old Emails"
    {
      email: volunteer&.email,
      old_emails: old_emails,
      case_number: active_casa_cases.keys.join(", "),
      volunteer_name: volunteer&.display_name,
      case_transition_aged_status: active_casa_cases.values.join(", ")
    }
  end
end
