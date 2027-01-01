require "csv"

class FollowupExportCsvService
  def initialize(casa_org)
    @casa_org = casa_org
  end

  def perform
    followups = @casa_org.followups.includes(:creator, case_contact: {casa_case: :volunteers})

    CSV.generate(headers: true) do |csv|
      # generate the header row
      csv << full_data.keys.map(&:to_s).map(&:titleize)
      # data rows
      followups.each do |followup|
        csv << full_data(followup).values
      end
    end
  end

  private

  def full_data(followup = nil)
    {
      case_number: followup&.case_contact&.casa_case&.case_number,
      "volunteer_name(s)": followup&.case_contact&.casa_case&.volunteers&.sort_by(&:display_name)&.map(&:display_name)&.join(" and "),
      note_creator_name: followup&.creator&.display_name,
      note: followup&.note
    }
  end
end
