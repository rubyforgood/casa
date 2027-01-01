class StandardCourtOrder < ApplicationRecord
  DEFAULT_STANDARD_COURT_ORDERS = [
    "Birth certificate for the Respondent’s",
    "Domestic Violence Education/Group",
    "Educational monitoring for the Respondent",
    "Educational or Vocational referrals",
    "Family therapy",
    "Housing support for the [parent]",
    "Independent living skills classes or workshops",
    "Individual therapy for the [parent]",
    "Individual therapy for the Respondent",
    "Learners’ permit for the Respondent, drivers’ education and driving hours when needed",
    "No contact with (mother, father, other guardian)",
    "Parenting Classes (mother, father, other guardian)",
    "Psychiatric Evaluation and follow all recommendations (child, mother, father, other guardian)",
    "Substance abuse assessment for the [parent]",
    "Substance Abuse Evaluation and follow all recommendations (child, mother, father, other guardian)",
    "Substance Abuse Treatment (child, mother, father, other guardian)",
    "Supervised visits",
    "Supervised visits at DSS",
    "Therapy (child, mother, father, other guardian)",
    "Tutor for the Respondent",
    "Urinalysis (child, mother, father, other guardian)",
    "Virtual Visits",
    "Visitation assistance for the Respondent to see [family]"
  ].freeze

  belongs_to :casa_org

  validates :value, presence: true, uniqueness: {scope: :casa_org_id, case_sensitive: false}

  scope :for_organization, ->(org) { where(casa_org: org) }
  scope :order_alphabetically, -> { order(:value) }

  def self.generate_for_org!(casa_org)
    DEFAULT_STANDARD_COURT_ORDERS.each do |value|
      find_or_create_by!(casa_org: casa_org, value: value)
    end
  end
end

# == Schema Information
#
# Table name: standard_court_orders
#
#  id          :bigint           not null, primary key
#  value       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#  casa_org_id :bigint           not null
#
# Indexes
#
#  index_standard_court_orders_on_casa_org_id            (casa_org_id)
#  index_standard_court_orders_on_casa_org_id_and_value  (casa_org_id,value) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (casa_org_id => casa_orgs.id)
#
