FactoryBot.define do
  factory :standard_court_order do
    sequence(:value) { |n| "Standard court order #{n}" }
    casa_org
  end
end
