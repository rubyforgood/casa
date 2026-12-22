require "rails_helper"

RSpec.describe VolunteerDatatable do
  let(:org) { CasaOrg.first }
  let(:supervisors) { Supervisor.all }
  let(:assigned_volunteers) { Volunteer.joins(:supervisor) }
  let(:subject) { described_class.new(org.volunteers, params).as_json }
  let(:additional_filters) do
    {
      active: %w[false true],
      supervisor: supervisors.pluck(:id),
      transition_aged_youth: %w[false true]
    }
  end
  let(:order_by) { "display_name" }
  let(:order_direction) { "asc" }
  let(:page) { 1 }
  let(:per_page) { 10 }
  let(:search_term) { nil }
  let(:params) do
    datatable_params(
      additional_filters: additional_filters,
      order_by: order_by,
      order_direction: order_direction,
      page: page,
      per_page: per_page,
      search_term: search_term
    )
  end

  # Pagination determinism. Without a tiebreaker, Postgres may return rows with equal sort keys in any
  # order per query, so with LIMIT/OFFSET a row can appear on two pages or on none. `raw_records` chains
  # `.order(:id)` after the requested column, which covers the fallback ordering too -- this asserts it,
  # because it is one line away from being dropped by someone tidying the query.
  describe "ordering determinism" do
    let(:org) { create(:casa_org) }

    def outer_order_by(order_by)
      params = datatable_params(
        additional_filters: {active: %w[false true], supervisor: [""] + Supervisor.pluck(:id),
                             transition_aged_youth: %w[false true]},
        order_by: order_by, order_direction: "asc", page: 1, per_page: 10, search_term: nil
      )
      # The SQL also contains a window function with its own ORDER BY, so take the last one.
      described_class.new(org.volunteers, params).send(:filtered_records).to_sql.split("ORDER BY").last
    end

    it "breaks ties on the primary key for a requested column" do
      expect(outer_order_by("supervisor_name")).to match(/supervisor_name asc NULLS LAST, "users"\."id" ASC/)
    end

    it "breaks ties on the primary key for the default ordering" do
      expect(outer_order_by(nil)).to match(/default_sort_order ASC, "users"\."id" ASC/)
    end

    it "paginates every row exactly once when the sort key is identical" do
      3.times { create(:volunteer, casa_org: org, display_name: "Same Name") }

      seen = (1..3).flat_map do |page|
        params = datatable_params(
          additional_filters: {active: %w[false true], supervisor: [""] + Supervisor.pluck(:id),
                               transition_aged_youth: %w[false true]},
          order_by: "display_name", order_direction: "asc", page: page, per_page: 1, search_term: nil
        )
        described_class.new(org.volunteers, params).send(:paginated_records).map(&:id)
      end

      expect(seen.uniq.size).to eq(3)
      expect(seen.sort).to eq(org.volunteers.pluck(:id).sort)
    end
  end

  describe ":has_transition_aged_youth_cases" do
    let(:volunteer_has_transition_aged_youth) { subject[:data].first[:has_transition_aged_youth_cases] }
    let(:non_transitional_birth) { 10.years.ago }
    let(:transitional_birth) { 16.years.ago }
    let(:org) { build :casa_org }
    let(:active_assignment) { true }

    context "with a volunteer with a case assignment" do
      let(:casa_case) { build :casa_case, casa_org: org, birth_month_year_youth: youth_month_year }
      let(:supervisor) { create :supervisor, casa_org: org }
      let(:volunteer) { create :volunteer, casa_org: org, supervisor: supervisor }

      before do
        create :case_assignment, volunteer: volunteer, casa_case: casa_case, active: active_assignment
      end

      context "which has a non-transition aged case" do
        let(:youth_month_year) { non_transitional_birth }

        it "is 'false'" do
          expect(volunteer_has_transition_aged_youth).to eq "false"
        end
      end

      context "which had (but no longer has) a transition aged case" do
        let(:youth_month_year) { transitional_birth }
        let(:active_assignment) { false }

        it "is 'false'" do
          expect(volunteer_has_transition_aged_youth).to eq "false"
        end
      end

      context "which has a transition aged case" do
        let(:youth_month_year) { transitional_birth }

        it "is 'true'" do
          expect(volunteer_has_transition_aged_youth).to eq "true"
        end
      end
    end
  end

  context "with supervisors who have volunteers who have cases" do
    before :all do
      DatabaseCleaner.strategy = :transaction
      DatabaseCleaner.start

      org = build(:casa_org)
      supervisors = create_list :supervisor, 3, casa_org: org

      supervisors.each do |supervisor|
        volunteers = create_list :volunteer, 2, casa_org: org, supervisor: supervisor

        volunteers.each_with_index do |volunteer, idx|
          volunteer.casa_cases << build(:casa_case, casa_org: org, birth_month_year_youth: (idx == 1) ? 10.years.ago : 16.years.ago)
        end
      end

      create_list :volunteer, 2, casa_org: org
    end

    after :all do
      DatabaseCleaner.clean
    end

    describe "order by" do
      let(:values) { subject[:data] }

      let(:check_attr_equality) do
        lambda { |model, idx|
          expect(values[idx][:id]).to eq model.id.to_s
        }
      end

      let(:check_asc_order) do
        lambda {
          sorted_models.each_with_index(&check_attr_equality)
        }
      end

      let(:check_desc_order) do
        lambda {
          sorted_models.reverse.each_with_index(&check_attr_equality)
        }
      end

      describe "display_name" do
        let(:order_by) { "display_name" }
        let(:sorted_models) { assigned_volunteers.order :display_name }

        context "when ascending" do
          it "is successful" do
            check_asc_order.call
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }

          it "is succesful" do
            check_desc_order.call
          end
        end
      end

      describe "email" do
        let(:order_by) { "email" }
        let(:sorted_models) { assigned_volunteers.order :email }

        context "when ascending" do
          it "is successful" do
            check_asc_order.call
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }

          it "is successful" do
            check_desc_order.call
          end
        end
      end

      describe "supervisor_name" do
        let(:order_by) { "supervisor_name" }

        # The DATABASE does this ordering, so the database decides what "sorted" means. Ruby's
        # `sort_by` is codepoint order, which puts "van der Berg" AFTER "Zoe Upper"; Postgres' en_US
        # collation is case-insensitive at the primary level and puts it before. Reproduced, and it is
        # why this example failed intermittently -- Faker hands out a lowercase-first display name
        # ("van der ...") often enough to matter. Asking Postgres to sort the same strings keeps the
        # expectation immune to every other collation subtlety too (punctuation, accents).
        let(:sorted_supervisor_names) do
          names = assigned_volunteers.map { |volunteer| volunteer.supervisor.display_name }
          ActiveRecord::Base.connection.select_values(
            ActiveRecord::Base.sanitize_sql_array(
              ["SELECT name FROM unnest(ARRAY[?]::text[]) AS name ORDER BY name", names]
            )
          )
        end
        # The datatable strips honorifics for display, so compare stripped -- after sorting on the raw
        # name, which is what the query orders by.
        let(:expected_names) { sorted_supervisor_names.map { |name| NamePresentation.strip_honorific(name) } }
        let(:actual_names) { values.map { |row| CGI.unescapeHTML(row[:supervisor][:name]) } }

        context "when ascending" do
          it "is successful" do
            expect(actual_names).to eq expected_names
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }

          it "is successful" do
            expect(actual_names).to eq expected_names.reverse
          end
        end
      end

      describe "active" do
        let(:order_by) { "active" }
        let(:sorted_models) { assigned_volunteers.order :active, :id }

        before do
          supervisors.each { |s| s.volunteers.first.update active: false }
        end

        context "when ascending" do
          it "is successful" do
            check_asc_order.call
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }
          let(:sorted_models) { assigned_volunteers.order :active, id: :desc }

          it "is successful" do
            check_desc_order.call
          end
        end
      end

      describe "has_transition_aged_youth_cases" do
        let(:order_by) { "has_transition_aged_youth_cases" }
        let(:transition_aged_youth_bool_to_int) do
          lambda { |volunteer|
            volunteer.casa_cases.exists?(birth_month_year_youth: ..CasaCase::TRANSITION_AGE.years.ago) ? 1 : 0
          }
        end
        let(:sorted_models) { assigned_volunteers.sort_by(&transition_aged_youth_bool_to_int) }

        context "when ascending" do
          it "is successful" do
            sorted_models.each_with_index do |model, idx|
              expect(values[idx][:has_transition_aged_youth_cases]).to eq model.casa_cases.exists?(birth_month_year_youth: ..CasaCase::TRANSITION_AGE.years.ago).to_s
            end
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }
          let(:sorted_models) { assigned_volunteers.sort_by(&transition_aged_youth_bool_to_int) }

          it "is successful" do
            sorted_models.reverse.each_with_index do |model, idx|
              expect(values[idx][:has_transition_aged_youth_cases]).to eq model.casa_cases.exists?(birth_month_year_youth: ..CasaCase::TRANSITION_AGE.years.ago).to_s
            end
          end
        end
      end

      describe "most_recent_attempt_occurred_at" do
        let(:order_by) { "most_recent_attempt_occurred_at" }
        let(:sorted_models) do
          assigned_volunteers.order(:id).sort_by { |v| v.case_contacts.maximum :occurred_at }
        end

        before do
          CasaCase.all.each_with_index { |cc, idx| cc.case_contacts << build(:case_contact, contact_made: true, creator: cc.volunteers.first, occurred_at: idx.days.ago) }
        end

        context "when ascending" do
          it "is successful" do
            check_asc_order.call
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }

          it "is successful" do
            check_desc_order.call
          end
        end
      end

      describe "contacts_made_in_past_days" do
        let(:order_by) { "contacts_made_in_past_days" }
        let(:volunteer1) { assigned_volunteers.first }
        let(:casa_case1) { volunteer1.casa_cases.first }
        let(:volunteer2) { assigned_volunteers.second }
        let(:casa_case2) { volunteer2.casa_cases.first }
        let(:sorted_models) do
          assigned_volunteers
            .order(:id)
            .sort_by { |v| v.case_contacts.where(occurred_at: 60.days.ago.to_date..).count }
            .sort_by { |v| v.case_contacts.exists?(occurred_at: 60.days.ago.to_date..) ? 0 : 1 }
        end

        before do
          4.times do |i|
            create(:case_contact, contact_made: true, casa_case: casa_case1, creator: volunteer1, occurred_at: (19 * (i + 1)).days.ago)
          end

          3.times do |i|
            create(:case_contact, contact_made: true, casa_case: casa_case2, creator: volunteer2, occurred_at: (29 * (i + 1)).days.ago)
          end
        end

        context "when ascending" do
          it "is successful" do
            expect(values.pluck(:contacts_made_in_past_days)).to eq ["2", "3", "", "", "", ""]
          end
        end

        context "when descending" do
          let(:order_direction) { "desc" }
          let(:sorted_models) do
            assigned_volunteers
              .order(id: :desc)
              .sort_by { |v| v.case_contacts.where(occurred_at: 60.days.ago.to_date..).count }
          end

          it "is successful" do
            expect(values.pluck(:contacts_made_in_past_days)).to eq ["3", "2", "", "", "", ""]
          end

          it "moves blanks to the end" do
            expect(values[0][:contacts_made_in_past_days]).not_to be_blank
          end
        end
      end
    end

    describe "search" do
      let(:volunteer) { assigned_volunteers.first }
      let(:search_term) { volunteer.display_name }

      describe "recordsTotal" do
        it "includes all volunteers" do
          expect(subject[:recordsTotal]).to eq org.volunteers.count
        end
      end

      describe "recordsFiltered" do
        it "includes filtered volunteers" do
          expect(subject[:recordsFiltered]).to eq 1
        end
      end

      describe "display_name" do
        it "is successful" do
          expect(subject[:data].length).to eq 1
          expect(subject[:data].first[:id]).to eq volunteer.id.to_s
        end
      end

      describe "email" do
        let(:search_term) { volunteer.email }

        it "is successful" do
          expect(subject[:data].length).to eq 1
          expect(subject[:data].first[:id]).to eq volunteer.id.to_s
        end
      end

      describe "supervisor_name" do
        let(:supervisor) { volunteer.supervisor }
        let(:search_term) { supervisor.display_name }
        let(:volunteers) { supervisor.volunteers }

        it "is successful" do
          expect(subject[:data].length).to eq volunteers.count
          expect(subject[:data].pluck(:id).sort).to eq volunteers.map { |v| v.id.to_s }.sort
        end
      end

      describe "case_numbers" do
        let(:casa_case) { volunteer.casa_cases.first }
        let(:search_term) { casa_case.case_number }

        # Sometimes the default case number is a substring of other case numbers
        before { casa_case.update case_number: Random.hex }

        it "is successful" do
          expect(subject[:data].length).to eq 1
          expect(subject[:data].first[:id]).to eq volunteer.id.to_s
        end

        context "when search term case number matches unassigned case" do
          let(:new_supervisor) { create(:supervisor, casa_org: casa_case.casa_org) }
          let(:new_casa_case) { create(:casa_case, :pre_transition, casa_org: casa_case.casa_org, case_number: "ABC-123") }
          let(:volunteer_1) { create(:volunteer, display_name: "Volunteer 1", casa_org: casa_case.casa_org, supervisor: new_supervisor) }
          let(:volunteer_2) { create(:volunteer, display_name: "Volunteer 2", casa_org: casa_case.casa_org, supervisor: new_supervisor) }
          let(:search_term) { new_casa_case.case_number }

          before do
            create(:case_assignment, casa_case: new_casa_case, volunteer: volunteer_1)
            create(:case_assignment, casa_case: new_casa_case, volunteer: volunteer_2, active: false)
          end

          it "does not include unassigned case matches in search results" do
            expect(subject[:data].length).to eq 1
            expect(subject[:data].first[:id]).to eq volunteer_1.id.to_s
          end
        end
      end
    end

    describe "filter" do
      describe "supervisor" do
        context "when unassigned excluded" do
          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to eq assigned_volunteers.count
          end
        end

        context "when unassigned included" do
          before { additional_filters[:supervisor] << nil }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to eq Volunteer.count
          end
        end

        context "when no selection" do
          before { additional_filters[:supervisor] = [] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to be_zero
          end
        end
      end

      describe "active" do
        before { assigned_volunteers.limit(3).update_all active: "false" }

        context "when active" do
          before { additional_filters[:active] = %w[true] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to eq assigned_volunteers.where(active: true).count
          end
        end

        context "when inactive" do
          before { additional_filters[:active] = %w[false] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to eq assigned_volunteers.where(active: false).count
          end
        end

        context "when both" do
          before { additional_filters[:active] = %w[false true] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to eq assigned_volunteers.count
          end
        end

        context "when no selection" do
          before { additional_filters[:active] = [] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq Volunteer.count
            expect(subject[:recordsFiltered]).to be_zero
          end
        end
      end

      describe "transition_aged_youth" do
        context "when yes" do
          before { additional_filters[:transition_aged_youth] = %w[true] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq 8
            expect(subject[:recordsFiltered]).to eq 3
          end
        end

        context "when no" do
          before { additional_filters[:transition_aged_youth] = %w[false] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq 8
            expect(subject[:recordsFiltered]).to eq 3
          end
        end

        context "when both" do
          before { additional_filters[:transition_aged_youth] = %w[false true] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq 8
            expect(subject[:recordsFiltered]).to eq 6
          end
        end

        context "when no selection" do
          before { additional_filters[:transition_aged_youth] = [] }

          it "is successful" do
            expect(subject[:recordsTotal]).to eq 8
            expect(subject[:recordsFiltered]).to be_zero
          end
        end
      end
    end

    describe "pagination" do
      let(:page) { 2 }
      let(:per_page) { 5 }

      it "is successful" do
        expect(subject[:data].length).to eq assigned_volunteers.count - 5
      end

      describe "recordsTotal" do
        it "includes all volunteers" do
          expect(subject[:recordsTotal]).to eq org.volunteers.count
        end
      end

      describe "recordsFiltered" do
        it "includes all filtered volunteers" do
          expect(subject[:recordsFiltered]).to eq assigned_volunteers.count
        end
      end
    end
  end

  describe "extra_languages filter" do
    let(:org) { build :casa_org }
    let(:supervisor) { create :supervisor, casa_org: org }
    let(:volunteer_with_language) { create :volunteer, casa_org: org, supervisor: supervisor }
    let(:volunteer_without_language) { create :volunteer, casa_org: org, supervisor: supervisor }
    let(:language) { create :language, casa_org: org }

    before do
      create :user_language, user: volunteer_with_language, language: language
    end

    context "when filtering for volunteers with extra languages with default ordering" do
      # Use an invalid order_by to trigger the default COALESCE ordering
      # which causes PG::InvalidColumnReference when combined with DISTINCT
      let(:order_by) { "invalid_column" }
      let(:additional_filters) do
        {
          active: %w[false true],
          supervisor: [supervisor.id],
          transition_aged_youth: %w[false true],
          extra_languages: %w[true]
        }
      end

      it "does not raise PG::InvalidColumnReference error" do
        # Bug: PG::InvalidColumnReference: ERROR: for SELECT DISTINCT, ORDER BY
        # expressions must appear in select list
        # This occurs because extra_languages filter adds .distinct but the default
        # ORDER BY COALESCE(users.display_name, users.email) is not in the SELECT list
        expect { subject }.not_to raise_error
      end

      it "returns only volunteers with languages" do
        expect(subject[:data].map { |d| d[:id].to_i }).to contain_exactly(volunteer_with_language.id)
      end
    end

    context "when filtering for volunteers without extra languages with default ordering" do
      let(:order_by) { "invalid_column" }
      let(:additional_filters) do
        {
          active: %w[false true],
          supervisor: [supervisor.id],
          transition_aged_youth: %w[false true],
          extra_languages: %w[false]
        }
      end

      it "does not raise PG::InvalidColumnReference error" do
        expect { subject }.not_to raise_error
      end
    end

    context "when filtering with multiple extra_languages options with default ordering" do
      let(:order_by) { "invalid_column" }
      let(:additional_filters) do
        {
          active: %w[false true],
          supervisor: [supervisor.id],
          transition_aged_youth: %w[false true],
          extra_languages: %w[true false]
        }
      end

      it "does not raise PG::InvalidColumnReference error" do
        expect { subject }.not_to raise_error
      end
    end
  end

  # The migrated (bespoke Pagy) VolunteersController#index path (#7398): index_count must
  # not pay for the case_contacts subqueries, and index_page must page ids first and then
  # compute the subquery columns for just the page's volunteers.
  describe "index_count and index_page" do
    let(:org) { create(:casa_org) }
    let(:supervisor) { create(:supervisor, casa_org: org) }
    let!(:volunteers) { create_list(:volunteer, 5, casa_org: org, supervisor: supervisor) }
    let!(:inactive_volunteer) { create(:volunteer, :inactive, casa_org: org, supervisor: supervisor) }
    let(:transition_case) { create(:casa_case, casa_org: org, birth_month_year_youth: CasaCase::TRANSITION_AGE.years.ago) }
    let!(:plain_case) { create(:casa_case, casa_org: org, birth_month_year_youth: 5.years.ago) }

    let(:params) do
      datatable_params(
        additional_filters: {
          active: %w[false true],
          supervisor: ["", supervisor.id.to_s],
          transition_aged_youth: %w[false true]
        },
        order_by: order_by,
        order_direction: "asc",
        page: 1,
        per_page: 25,
        search_term: nil
      )
    end
    let(:order_by) { "display_name" }
    let(:datatable) { described_class.new(org.volunteers, params) }

    before do
      volunteers.each_with_index do |volunteer, idx|
        casa_case = idx.zero? ? transition_case : plain_case
        create(:case_assignment, volunteer: volunteer, casa_case: casa_case)
        create_list(:case_contact, 2, creator: volunteer, casa_case: casa_case, contact_made: true, occurred_at: 1.day.ago)
      end
    end

    describe "#index_count" do
      it "equals the distinct filtered records count" do
        expect(datatable.index_count).to eq(datatable.send(:filtered_records).distinct.count("users.id"))
        expect(datatable.index_count).to eq(6)
      end

      it "does not join any case_contacts subquery for the default filters" do
        sql = datatable.send(:count_relation).to_sql
        expect(sql).not_to include("ROW_NUMBER")
        expect(sql).not_to include("case_contacts")
        expect(sql).to include("supervisor_volunteers")
      end

      context "with a single-value transition_aged_youth filter" do
        before { params[:additional_filters][:transition_aged_youth] = %w[true] }

        it "counts only volunteers with transition-aged-youth cases, joining only that subquery" do
          expect(datatable.index_count).to eq(1)
          sql = datatable.send(:count_relation).to_sql
          expect(sql).to include("case_assignments")
          expect(sql).not_to include("ROW_NUMBER")
          expect(sql).not_to include("case_contacts")
        end
      end

      context "with a search term" do
        let(:params) do
          datatable_params(
            additional_filters: {active: %w[false true], supervisor: ["", supervisor.id.to_s], transition_aged_youth: %w[false true]},
            order_by: "display_name", order_direction: "asc", page: 1, per_page: 25,
            search_term: volunteers.first.display_name
          )
        end

        it "searches supervisor name/email too, so the supervisor join is present" do
          expect(datatable.index_count).to eq(1)
          expect(datatable.send(:count_relation).to_sql).to include("supervisor_volunteers")
        end
      end
    end

    describe "#index_page" do
      it "returns the first page ordered by display_name with the subquery columns populated" do
        page = datatable.index_page(offset: 0, limit: 2)
        expect(page.map(&:id)).to eq(org.volunteers.order(:display_name, :id).limit(2).map(&:id))

        with_transition = page.find { |v| v.id == volunteers.first.id }
        expect(with_transition.has_transition_aged_youth_cases).to eq(true)
        expect(with_transition.contacts_made_in_past_days).to eq(2)
        expect(with_transition.most_recent_attempt_occurred_at).to be_within(1.minute).of(1.day.ago)
        expect(with_transition.supervisor_name).to eq(supervisor.display_name)
        expect(with_transition.casa_cases).to be_loaded
        expect(with_transition.languages).to be_loaded
      end

      # disable_prosopite: looping pages re-runs the same fixed set of queries per page,
      # which Prosopite reads as an N+1 even though index_page is a fixed 2-3 queries.
      it "paginates every volunteer exactly once across pages", disable_prosopite: true do
        seen = (0...6).step(2).flat_map { |offset| datatable.index_page(offset: offset, limit: 2).map(&:id) }
        expect(seen.uniq.size).to eq(6)
        expect(seen.sort).to eq(org.volunteers.pluck(:id).sort)
      end

      it "returns an empty array when the page is empty" do
        expect(datatable.index_page(offset: 100, limit: 25)).to eq([])
      end

      it "restricts the page-load subqueries to the page's volunteer ids" do
        ids = datatable.index_page(offset: 0, limit: 2).map(&:id)
        sql = datatable.send(:raw_records, volunteer_ids: ids).where(users: {id: ids}).to_sql
        expect(sql).to include("ROW_NUMBER")
        ids.each { |id| expect(sql).to include(id.to_s) }
        expect(sql).to match(/"case_contacts"\."creator_id" IN \(/)
      end

      it "pages ids without any case_contacts subquery for the default display_name sort" do
        sql = datatable.send(:paged_relation).to_sql
        expect(sql).not_to include("ROW_NUMBER")
        expect(sql).not_to include("case_contacts")
        expect(sql).to include("ORDER BY display_name asc NULLS LAST")
      end

      context "when sorting by a subquery column" do
        let(:order_by) { "contacts_made_in_past_days" }

        it "joins only that subquery for ordering and still returns the right page" do
          sql = datatable.send(:paged_relation).to_sql
          expect(sql).to include("contacts_made_in_past_days")
          expect(sql).not_to include("ROW_NUMBER")

          page = datatable.index_page(offset: 0, limit: 25)
          expect(page.map(&:id).sort).to eq(org.volunteers.pluck(:id).sort)
          # the inactive volunteer has no contacts, so its count is NULL
          expect(page.map { |v| v.contacts_made_in_past_days }.compact).to all(eq(2))
        end
      end

      context "with an extra_languages filter" do
        let(:language) { create(:language, casa_org: org) }
        let(:params) do
          datatable_params(
            additional_filters: {
              active: %w[false true],
              supervisor: ["", supervisor.id.to_s],
              transition_aged_youth: %w[false true],
              extra_languages: %w[true]
            },
            order_by: "display_name", order_direction: "asc", page: 1, per_page: 25, search_term: nil
          )
        end

        before { create(:user_language, user: volunteers.first, language: language) }

        it "counts and pages only volunteers with languages" do
          expect(datatable.index_count).to eq(1)
          expect(datatable.index_page(offset: 0, limit: 25).map(&:id)).to eq([volunteers.first.id])
        end
      end
    end
  end
end
