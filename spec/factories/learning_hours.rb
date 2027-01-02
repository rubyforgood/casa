FactoryBot.define do
  factory :learning_hour do
    user { User.first || create(:user) }
    name { Faker::Book.title }
    duration_minutes { 25 }
    duration_hours { 1 }
    # Never before January 1: "this year" totals would drop the entry in the first days of a year.
    occurred_at { [2.days.ago, Time.current.beginning_of_year].max }
    learning_hour_type { LearningHourType.first || create(:learning_hour_type) }
  end
end
