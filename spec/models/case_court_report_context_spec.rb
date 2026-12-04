# frozen_string_literal: true

require "rails_helper"
require "sablon"

A_TIMEZONE = "America/New_York"

RSpec.describe CaseCourtReportContext, type: :model do
  let(:volunteer) { create(:volunteer, :with_casa_cases) }
  let(:path_to_template) { Rails.root.join("app/documents/templates/default_report_template.docx").to_s }
  let(:path_to_report) { Rails.root.join("tmp/test_report.docx").to_s }

  before do
    travel_to Time.zone.local(2021, 1, 1, 12, 0, 0)
  end

  describe "#context" do
    it "has the right shape" do
      date = 1.day.ago
      court_date = build(:court_date, :with_hearing_type, date: date)
      context = create(:case_court_report_context, court_date: court_date)

      allow(context).to receive(:case_details).and_return({})
      allow(context).to receive(:case_contacts).and_return([])
      allow(context).to receive(:case_orders).and_return([])
      allow(context).to receive(:org_address).and_return(nil)
      allow(context).to receive(:volunteer_info).and_return({})
      allow(context).to receive(:latest_hearing_date).and_return("")
      allow(context).to receive(:court_topics).and_return({})

      expected_shape = {
        created_date: "January 1, 2021",
        casa_case: {},
        case_contacts: [],
        case_court_orders: [],
        case_mandates: [],
        latest_hearing_date: "",
        org_address: nil,
        volunteer: {},
        hearing_type_name: court_date.hearing_type.name,
        case_topics: []
      }

      expect(context.context).to eq(expected_shape)
    end
  end

  describe "case_orders" do
    it "returns the correct shape" do
      court_orders = [
        build(:case_court_order, text: "Court order 1", implementation_status: :unimplemented),
        build(:case_court_order, text: "Court order 2", implementation_status: :implemented)
      ]
      expected = [
        {order: "Court order 1", status: "Unimplemented"},
        {order: "Court order 2", status: "Implemented"}
      ]
      context = build_stubbed(:case_court_report_context)

      expect(context.case_orders(court_orders)).to match_array(expected)
    end
  end

  describe "org_address" do
    let(:volunteer) { create(:volunteer) }
    let(:context) { build(:case_court_report_context, volunteer: volunteer) }

    context "when volunteer and default template are provided" do
      it "returns the CASA org address" do
        path_to_template = "default_report_template.docx"
        expected_address = volunteer.casa_org.address

        expect(context.org_address(path_to_template)).to eq(expected_address)
      end
    end

    context "when volunteer is provided but not default template" do
      it "returns nil" do
        path_to_template = "some_other_template.docx"

        expect(context.org_address(path_to_template)).to be_nil
      end
    end

    context "when volunteer is not provided" do
      let(:context) { build(:case_court_report_context, volunteer: false) }

      it "returns nil" do
        path_to_template = "default_report_template.docx"
        expect(context.org_address(path_to_template)).to be_nil
      end
    end
  end

  describe "#latest_hearing_date" do
    context "when casa_case has court_dates" do
      let(:court_date) { build(:court_date, date: 2.day.ago) }
      let(:casa_case) { create(:casa_case, court_dates: [court_date]) }
      let(:instance) { build(:case_court_report_context, casa_case: casa_case) }

      it "returns the formatted date" do
        expect(instance.latest_hearing_date).to eq("December 30, 2020") # 2 days before spec default date
      end
    end

    context "when most recent past court date is nil" do
      let(:instance) { build(:case_court_report_context) }

      it "returns the placeholder string" do
        expect(instance.latest_hearing_date).to eq("___<LATEST HEARING DATE>____")
      end
    end

    context "when there are multiple hearing dates" do
      let(:casa_case_with_court_dates) {
        casa_case = create(:casa_case)

        casa_case.court_dates << build(:court_date, date: 9.months.ago)
        casa_case.court_dates << build(:court_date, date: 3.months.ago)
        casa_case.court_dates << build(:court_date, date: 15.months.ago)

        casa_case
      }

      let(:court_report_context_with_latest_hearing_date) { build(:case_court_report_context, casa_case: casa_case_with_court_dates) }

      it "sets latest_hearing_date as the latest past court date" do
        expect(court_report_context_with_latest_hearing_date.latest_hearing_date).to eq("October 1, 2020")
      end
    end
  end

  describe "#calculate_date_range" do
    context "when @time_zone is set" do
      it "converts to provided timezone" do
        context = build_context(start_date: 10.day.ago, end_date: 2.day.ago, court_date: nil, time_zone: A_TIMEZONE)
        expect(context.date_range).to eq(zone_days_ago(10)..zone_days_ago(2))
      end

      it "uses current time if end_date not provided" do
        context = build_context(start_date: 10.day.ago, end_date: nil, court_date: nil, time_zone: A_TIMEZONE)
        expect(context.date_range).to eq(zone_days_ago(10)..nil)
      end

      it "uses court date if available if no start_date" do
        context = build_context(start_date: nil, end_date: 2.day.ago, court_date: 6.day.ago, time_zone: A_TIMEZONE)
        expect(context.date_range).to eq(zone_days_ago(6)..zone_days_ago(2))
      end

      it "uses nil(includes everything) if no court date or start_date" do
        context = build_context(start_date: nil, end_date: 2.day.ago, court_date: nil, time_zone: A_TIMEZONE)

        expect(context.date_range).to eq(nil..zone_days_ago(2))
      end
    end

    context "when @time_zone is not set" do
      it "uses server time zone" do
        context = build_context(start_date: 10.day.ago, end_date: 2.day.ago, court_date: nil, time_zone: nil)
        expect(context.date_range).to eq(days_ago(10)..days_ago(2))
      end

      it "uses nil if end_date not provided" do
        context = build_context(start_date: 10.day.ago, end_date: nil, court_date: nil, time_zone: nil)
        expect(context.date_range).to eq(days_ago(10)..nil)
      end

      it "uses court date if available if no start_date" do
        context = build_context(start_date: nil, end_date: 2.day.ago, court_date: 6.day.ago, time_zone: nil)
        expect(context.date_range).to eq(days_ago(6)..days_ago(2))
      end

      it "uses nil if no court date or start_date" do
        context = build_context(start_date: nil, end_date: 2.day.ago, court_date: nil, time_zone: nil)

        expect(context.date_range).to eq(nil..days_ago(2))
      end
    end
  end

  describe "#court_topics" do
    let(:org) { create(:casa_org) }
    let(:casa_case) { create(:casa_case, casa_org: org) }
    let(:topics) { [1, 2, 3].map { |i| create(:contact_topic, casa_org: org, question: "Question #{i}", details: "Details #{i}") } }
    let(:contacts) do
      [1, 2, 3, 4].map do |i|
        create(:case_contact,
          casa_case: casa_case,
          occurred_at: 1.month.ago + i.days,
          contact_types: [
            create(:contact_type, name: "Type A#{i}"),
            create(:contact_type, name: "Type B#{i}")
          ])
      end
    end

    context "when given data" do
      before do
        # Contact 1 Answers
        create(:contact_topic_answer, case_contact: contacts[0], contact_topic: topics[0], value: "Answer 1")
        create(:contact_topic_answer, case_contact: contacts[0], contact_topic: topics[1], value: "Answer 2")

        # Contact 2 Answers
        create(:contact_topic_answer, case_contact: contacts[1], contact_topic: topics[0], value: "Answer 3")
        create(:contact_topic_answer, case_contact: contacts[1], contact_topic: topics[2], value: nil)

        # Contact 3 Answers
        create(:contact_topic_answer, case_contact: contacts[2], contact_topic: topics[1], value: "Answer 5")
        create(:contact_topic_answer, case_contact: contacts[2], contact_topic: topics[2], value: "")

        # Contacts that will be filtered
        one_day_ago_contact = create(:case_contact, casa_case: casa_case, medium_type: "in-person", occurred_at: 1.day.ago)
        create_list(:contact_topic_answer, 2, case_contact: one_day_ago_contact, contact_topic: topics[0], value: "Answer From One Day Ago")

        one_year_ago_contact = create(:case_contact, casa_case: casa_case, medium_type: "in-person", occurred_at: 1.year.ago)
        create_list(:contact_topic_answer, 2, case_contact: one_year_ago_contact, contact_topic: topics[0], value: "Answer From One Year Ago")

        other_case = create(:casa_case, casa_org: org)
        other_case_contact = create(:case_contact, casa_case: other_case, medium_type: "in-person", occurred_at: 1.month.ago)
        create_list(:contact_topic_answer, 2, case_contact: other_case_contact, contact_topic: topics[0], value: "Answer From Another Case")
      end

      it "returns a hash of topics with the correct shape" do
        court_topics = build(:case_court_report_context, casa_case: casa_case).court_topics

        expect(court_topics).to be_a(Hash)

        expect(court_topics.keys).to all(a_kind_of(String))
        expect(court_topics.values).to all(
          a_hash_including(
            topic: a_kind_of(String),
            details: "",
            answers: all(
              a_hash_including(
                date: a_string_matching(/\d{2}\/\d{2}\/\d{2}/),
                medium: a_kind_of(String),
                value: a_kind_of(String)
              )
            )
          )
        )
      end

      it "returns topics related to the case" do
        court_topics = build(:case_court_report_context, casa_case: casa_case).court_topics

        expect(court_topics.keys).to match_array(["Question 1", "Question 2", "Question 3"])
        expect(court_topics["Question 1"][:answers].pluck(:value)).to match_array(
          ["Answer From One Year Ago", "Answer 1", "Answer 3", "Answer From One Day Ago"]
        )
        expect(court_topics["Question 2"][:answers].pluck(:value)).to match_array(["Answer 2", "Answer 5"])
        expect(court_topics["Question 3"][:answers].pluck(:value)).to match_array(["No Answer Provided", "No Answer Provided"])
      end

      it "filters by date range" do
        court_topics = build(:case_court_report_context, start_date: 45.day.ago.to_s, end_date: 5.day.ago.to_s, casa_case: casa_case).court_topics

        expect(court_topics.keys).to match_array(["Question 1", "Question 2", "Question 3"])
        expect(court_topics["Question 1"][:answers].pluck(:value)).to match_array(["Answer 1", "Answer 3"])
      end

      it "filters answers from topics set be excluded from court report" do
        topics[0].update(exclude_from_court_report: true)

        court_topics = build(:case_court_report_context, casa_case: casa_case).court_topics

        expect(court_topics.keys).not_to include("Question 1")
        expect(court_topics.keys).to include("Question 2", "Question 3")
      end
    end

    context "when some topics have no answers" do
      it "omits unanswered topics by default" do
        create(:contact_topic_answer, case_contact: contacts[0], contact_topic: topics[0], value: "Answer 1")

        court_topics = build(:case_court_report_context, casa_case: casa_case).court_topics

        expect(court_topics.keys).to eq(["Question 1"])
        expect(court_topics["Question 1"][:answers].pluck(:value)).to eq(["Answer 1"])
      end

      it "includes unanswered topics when requested" do
        create(:contact_topic_answer, case_contact: contacts[0], contact_topic: topics[0], value: "Answer 1")

        court_topics = build(:case_court_report_context, casa_case: casa_case, include_empty_topics: true).court_topics

        expect(court_topics.keys).to eq(["Question 1", "Question 2", "Question 3"])
        expect(court_topics["Question 2"][:answers]).to eq([])
        expect(court_topics["Question 3"][:answers]).to eq([])
      end

      it "does not include unanswered topics that are inactive" do
        topics[1].update!(active: false)

        court_topics = build(:case_court_report_context, casa_case: casa_case, include_empty_topics: true).court_topics

        expect(court_topics.keys).to eq(["Question 1", "Question 3"])
      end

      it "does not include unanswered topics excluded from the court report" do
        topics[1].update!(exclude_from_court_report: true)

        court_topics = build(:case_court_report_context, casa_case: casa_case, include_empty_topics: true).court_topics

        expect(court_topics.keys).to eq(["Question 1", "Question 3"])
      end

      it "does not include topics from other organizations" do
        topics
        create(:contact_topic, question: "Other Org Question")

        court_topics = build(:case_court_report_context, casa_case: casa_case, include_empty_topics: true).court_topics

        expect(court_topics.keys).to eq(["Question 1", "Question 2", "Question 3"])
      end
    end

    context "when answers occur in a different order than the topics were created" do
      it "orders topics alphabetically" do
        topics[0].update!(question: "Zulu")
        topics[1].update!(question: "Alpha")
        topics[2].update!(question: "Middle")
        create(:contact_topic_answer, case_contact: contacts[0], contact_topic: topics[2], value: "Earliest answer")
        create(:contact_topic_answer, case_contact: contacts[1], contact_topic: topics[1], value: "Middle answer")
        create(:contact_topic_answer, case_contact: contacts[2], contact_topic: topics[0], value: "Latest answer")

        court_topics = build(:case_court_report_context, casa_case: casa_case).court_topics

        expect(court_topics.keys).to eq(["Alpha", "Middle", "Zulu"])
      end
    end

    context "when an inactive topic has answers" do
      it "includes the topic and its answers" do
        topics[1].update!(active: false)
        create(:contact_topic_answer, case_contact: contacts[0], contact_topic: topics[1], value: "Answer before deactivation")

        court_topics = build(:case_court_report_context, casa_case: casa_case).court_topics

        expect(court_topics.keys).to eq(["Question 2"])
        expect(court_topics["Question 2"][:answers].pluck(:value)).to eq(["Answer before deactivation"])
      end
    end

    context "when there are no contact topics" do
      it "returns an empty hash" do
        court_report_context = build(:case_court_report_context, start_date: 45.day.ago.to_s, end_date: 5.day.ago.to_s, casa_case: casa_case)
        expect(court_report_context.court_topics).to eq({})
      end
    end
  end

  describe "#filtered_interviewees" do
    it "filters based on date range" do
      casa_case = create(:casa_case)
      court_report_context = build(:case_court_report_context, start_date: 5.day.ago.to_s, end_date: 5.day.ago.to_s, casa_case: casa_case)

      create_list(:case_contact, 3, occurred_at: 10.day.ago, casa_case: casa_case)
      create_list(:case_contact, 3, occurred_at: 1.day.ago, casa_case: casa_case)
      included_interviewee = create(:case_contact, occurred_at: 5.day.ago, casa_case: casa_case)

      result = court_report_context.filtered_interviewees.map(&:case_contact)

      expect(result).to contain_exactly(included_interviewee)
    end

    it "filters if start of date range is nil" do
      casa_case = create(:casa_case)
      court_report_context = build(:case_court_report_context, start_date: nil, end_date: 5.day.ago.to_s, casa_case: casa_case)

      create_list(:case_contact, 3, occurred_at: 1.day.ago, casa_case: casa_case)
      interviewees = create_list(:case_contact, 3, occurred_at: 10.day.ago, casa_case: casa_case)
      interviewees.append(create(:case_contact, occurred_at: 5.day.ago, casa_case: casa_case))

      result = court_report_context.filtered_interviewees.map(&:case_contact)

      expect(result).to match_array(interviewees)
    end

    it "filters if end of date range is nil" do
      casa_case = create(:casa_case)
      court_report_context = build(:case_court_report_context, start_date: 5.day.ago.to_s, end_date: nil, casa_case: casa_case)

      create_list(:case_contact, 3, occurred_at: 10.day.ago, casa_case: casa_case)
      interviewees = create_list(:case_contact, 3, occurred_at: 1.day.ago, casa_case: casa_case)
      interviewees.append(create(:case_contact, occurred_at: 5.day.ago, casa_case: casa_case))

      result = court_report_context.filtered_interviewees.map(&:case_contact)

      expect(result).to match_array(interviewees)
    end

    it "does not filter if both start and end of date range are nil" do
      casa_case = create(:casa_case)
      court_report_context = build(:case_court_report_context, start_date: nil, end_date: nil, casa_case: casa_case)

      create_list(:case_contact, 3, occurred_at: 10.day.ago, casa_case: casa_case)
      create_list(:case_contact, 3, occurred_at: 1.day.ago, casa_case: casa_case)
      create(:case_contact, occurred_at: 5.day.ago, casa_case: casa_case)

      result = court_report_context.filtered_interviewees.map(&:case_contact)

      expect(result).to match_array(CaseContact.all)
    end

    it "returns an empty array if there are no interviewees" do
      casa_case = create(:casa_case)
      court_report_context = build(:case_court_report_context, start_date: 5.day.ago.to_s, end_date: nil, casa_case: casa_case)

      result = court_report_context.filtered_interviewees.map(&:case_contact)

      expect(result).to be_empty
    end

    it "orders interviewees by contact type group and name" do
      casa_case = create(:casa_case)
      family_group = create(:contact_type_group, casa_org: casa_case.casa_org, name: "Family")
      health_group = create(:contact_type_group, casa_org: casa_case.casa_org, name: "Health")
      therapist = create(:contact_type, contact_type_group: health_group, name: "Therapist")
      aunt = create(:contact_type, contact_type_group: family_group, name: "Aunt")
      counselor = create(:contact_type, contact_type_group: health_group, name: "Counselor")
      create(:case_contact, casa_case: casa_case, contact_types: [therapist, aunt, counselor])

      result = build(:case_court_report_context, casa_case: casa_case).filtered_interviewees

      expect(result.map { |interviewee| interviewee.contact_type.name }).to eq(["Aunt", "Counselor", "Therapist"])
    end
  end

  describe "#context" do
    let(:court_report_context) { build(:case_court_report_context) }

    describe ":created_date" do
      it "has a created date equal to the current date" do
        expect(court_report_context.context[:created_date]).to eq("January 1, 2021")
      end
    end
  end

  describe "#volunteer_info" do
    let(:volunteer) { create(:volunteer, display_name: "Y>cy%F7v;\\].-g$", supervisor: build(:supervisor, display_name: "Mm^ED;`zg(g<Z]q")) }
    let(:context) { build(:case_court_report_context, volunteer: volunteer) }

    it "correctly transforms the info" do
      expected = {
        name: "Y>cy%F7v;\\].-g$",
        supervisor_name: "Mm^ED;`zg(g<Z]q",
        assignment_date: "January 1, 2021" # This is the default set in the spec
      }

      expect(context.volunteer_info).to eq(expected)
    end
  end

  describe "organization timezone and date-only range boundaries" do
    it "includes afternoon/evening contacts on the selected end_date in America/Los_Angeles" do
      la_org = create(:casa_org, time_zone: "America/Los_Angeles")
      la_zone = ActiveSupport::TimeZone["America/Los_Angeles"]
      la_case = create(:casa_case, casa_org: la_org)

      before_start = create(:case_contact, casa_case: la_case, occurred_at: la_zone.local(2020, 12, 19, 23, 59, 59))
      start_midnight = create(:case_contact, casa_case: la_case, occurred_at: la_zone.local(2020, 12, 20, 0, 0, 0))
      end_evening = create(:case_contact, casa_case: la_case, occurred_at: la_zone.local(2020, 12, 23, 18, 30, 0))
      next_day = create(:case_contact, casa_case: la_case, occurred_at: la_zone.local(2020, 12, 24, 0, 0, 0))

      report_context = build(
        :case_court_report_context,
        casa_case: la_case,
        start_date: "2020-12-20",
        end_date: "2020-12-23",
        time_zone: "Asia/Tokyo"
      )

      expect(report_context.filtered_interviewees.map(&:case_contact))
        .to contain_exactly(start_midnight, end_evening)
      expect(report_context.filtered_interviewees.map(&:case_contact)).not_to include(before_start, next_day)
    end

    it "preserves exact timestamp inputs without expanding to full days" do
      la_org = create(:casa_org, time_zone: "America/Los_Angeles")
      la_zone = ActiveSupport::TimeZone["America/Los_Angeles"]
      la_case = create(:casa_case, casa_org: la_org)

      in_range = create(:case_contact, casa_case: la_case, occurred_at: la_zone.local(2020, 12, 23, 12, 0, 0))
      after_cutoff = create(:case_contact, casa_case: la_case, occurred_at: la_zone.local(2020, 12, 23, 15, 0, 0))

      report_context = build(
        :case_court_report_context,
        casa_case: la_case,
        start_date: la_zone.local(2020, 12, 23, 10, 0, 0),
        end_date: la_zone.local(2020, 12, 23, 14, 0, 0)
      )

      expect(report_context.filtered_interviewees.map(&:case_contact)).to contain_exactly(in_range)
      expect(report_context.filtered_interviewees.map(&:case_contact)).not_to include(after_cutoff)
    end

    it "ignores blank or invalid time_zone args and formats in organization timezone even under UTC" do
      kolkata_org = create(:casa_org, time_zone: "Asia/Kolkata")
      kolkata_case = create(:casa_case, casa_org: kolkata_org)

      travel_to Time.utc(2020, 12, 31, 20, 0, 0) do # 2021-01-01 01:30 IST
        Time.use_zone("UTC") do
          report_context = build(
            :case_court_report_context,
            casa_case: kolkata_case,
            time_zone: "Invalid/Zone",
            start_date: "",
            end_date: ""
          )

          expect(report_context.context[:created_date]).to eq("January 1, 2021")
        end
      end
    end
  end
end

def build_context(start_date:, end_date:, court_date:, time_zone:)
  args = {time_zone: time_zone, start_date: start_date.to_s, end_date: end_date.to_s}

  if court_date
    court_date_object = build(:court_date, date: court_date)
    court_case = create(:casa_case, court_dates: [court_date_object])
    args[:casa_case] = court_case if court_date
  end

  build(:case_court_report_context, **args)
end

def zone_days_ago(days)
  ActiveSupport::TimeZone.new(A_TIMEZONE).now - days.days
end

def days_ago(days)
  days.days.ago
end
