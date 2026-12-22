require "rails_helper"

RSpec.describe ApplicationDatatable do
  let(:datatable_class) do
    Class.new(described_class) do
      const_set(:ORDERABLE_FIELDS, %w[id name display_name])

      private

      def data
        records.map do |org|
          {
            id: org.id,
            name: org.name,
            display_name: org.display_name,
            nested: {label: org.display_name},
            tags: [org.name]
          }
        end
      end

      def raw_records
        base_relation.order(build_order_clause || :id)
      end
    end
  end

  let(:searchable_datatable_class) do
    Class.new(datatable_class) do
      private

      def filtered_records
        relation = raw_records
        if search_term.present?
          pattern = "%#{ActiveRecord::Base.sanitize_sql_like(search_term)}%"
          relation = relation.where("name ILIKE :pattern OR display_name ILIKE :pattern", pattern: pattern)
        end

        twilio_filter = additional_filters[:twilio_enabled]
        unless twilio_filter.nil?
          relation = relation.where(
            bool_filter(twilio_filter) { ["twilio_enabled = ?", twilio_filter.first == "true"] }
          )
        end

        relation
      end
    end
  end

  let(:order_by) { "id" }
  let(:order_direction) { "asc" }
  let(:page) { nil }
  let(:per_page) { nil }
  let(:search_term) { nil }
  let(:additional_filters) { {} }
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

  describe "initialization and serialization" do
    let!(:org) { create(:casa_org, name: "Org Alpha", display_name: "Alpha") }
    let(:base_relation) { CasaOrg.where(id: org.id) }
    let(:datatable) { datatable_class.new(base_relation, params) }

    it "exposes base_relation, params, and DEFAULT_PER_PAGE" do
      expect(datatable.base_relation).to eq(base_relation)
      expect(datatable.params).to eq(params)
      expect(described_class::DEFAULT_PER_PAGE).to eq(10)
    end

    it "serializes data, recordsFiltered, and recordsTotal via as_json and to_json" do
      expected_payload = {
        data: [
          {
            id: org.id.to_s,
            name: "Org Alpha",
            display_name: "Alpha",
            nested: {label: "Alpha"},
            tags: ["Org Alpha"]
          }
        ],
        recordsFiltered: 1,
        recordsTotal: 1
      }

      expect(datatable.as_json).to eq(expected_payload)
      expect(JSON.parse(datatable.to_json, symbolize_names: true)).to eq(expected_payload)
    end
  end

  describe "HTML sanitization" do
    let!(:xss_org) do
      create(
        :casa_org,
        name: "<script>alert('xss')</script>",
        display_name: "<b>Bold & Proud</b>"
      )
    end
    let(:base_relation) { CasaOrg.where(id: xss_org.id) }
    let(:result) { datatable_class.new(base_relation, params).as_json }

    it "recursively HTML-escapes scalar, hash, and array values in data" do
      row = result[:data].first

      expect(row[:id]).to eq(escaped(xss_org.id))
      expect(row[:name]).to eq("&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;")
      expect(row[:display_name]).to eq("&lt;b&gt;Bold &amp; Proud&lt;/b&gt;")
      expect(row[:nested][:label]).to eq("&lt;b&gt;Bold &amp; Proud&lt;/b&gt;")
      expect(row[:tags]).to eq(["&lt;script&gt;alert(&#39;xss&#39;)&lt;/script&gt;"])
    end
  end

  describe "pagination" do
    context "when length and start are omitted" do
      let!(:orgs) { (1..12).map { |i| create(:casa_org, name: format("Default Page Org %02d", i)) } }
      let(:base_relation) { CasaOrg.where(id: orgs.map(&:id)) }
      let(:result) { datatable_class.new(base_relation, params).as_json }

      it "defaults to DEFAULT_PER_PAGE records starting at offset 0" do
        expect(result[:data].length).to eq(described_class::DEFAULT_PER_PAGE)
        expect(result[:data].pluck(:id)).to eq(orgs.first(10).map { |org| org.id.to_s })
        expect(result[:recordsFiltered]).to eq(12)
        expect(result[:recordsTotal]).to eq(12)
      end
    end

    context "when start and length params are provided" do
      let!(:orgs) { (1..5).map { |i| create(:casa_org, name: format("Paged Org %02d", i)) } }
      let(:base_relation) { CasaOrg.where(id: orgs.map(&:id)) }

      it "returns the requested slice using page and per_page params" do
        page_two_params = datatable_params(order_by: "id", page: 2, per_page: 2)
        result = datatable_class.new(base_relation, page_two_params).as_json

        expect(result[:data].pluck(:id)).to eq(orgs[2, 2].map { |org| org.id.to_s })
        expect(result[:recordsFiltered]).to eq(5)
        expect(result[:recordsTotal]).to eq(5)
      end

      it "returns remaining records on a partial final page" do
        final_page_params = params.merge(start: "4", length: "2")
        result = datatable_class.new(base_relation, final_page_params).as_json

        expect(result[:data].pluck(:id)).to eq([orgs.last.id.to_s])
        expect(result[:recordsFiltered]).to eq(5)
        expect(result[:recordsTotal]).to eq(5)
      end

      it "returns an empty data array when start exceeds total records" do
        past_end_params = params.merge(start: 10, length: 2)
        result = datatable_class.new(base_relation, past_end_params).as_json

        expect(result[:data]).to be_empty
        expect(result[:recordsFiltered]).to eq(5)
        expect(result[:recordsTotal]).to eq(5)
      end
    end
  end

  describe "ordering" do
    let!(:bravo_org) { create(:casa_org, name: "Bravo Org", display_name: "Bravo") }
    let!(:alpha_org) { create(:casa_org, name: "Alpha Org", display_name: "Alpha") }
    let!(:nil_display_org) { create(:casa_org, name: "Charlie Org", display_name: nil) }
    let(:base_relation) { CasaOrg.where(id: [bravo_org.id, alpha_org.id, nil_display_org.id]) }
    let(:result) { datatable_class.new(base_relation, params).as_json }

    context "when ordering ascending on an allowlisted column" do
      let(:order_by) { "name" }
      let(:order_direction) { "asc" }

      it "sorts records in ascending order" do
        expect(result[:data].pluck(:name)).to eq(["Alpha Org", "Bravo Org", "Charlie Org"])
      end
    end

    context "when ordering descending on an allowlisted column" do
      let(:order_by) { "name" }
      let(:order_direction) { "desc" }

      it "sorts records in descending order" do
        expect(result[:data].pluck(:name)).to eq(["Charlie Org", "Bravo Org", "Alpha Org"])
      end
    end

    context "when column name differs in case from ORDERABLE_FIELDS" do
      let(:order_by) { "Name" }
      let(:order_direction) { "DESC" }

      it "matches ORDERABLE_FIELDS and direction case-insensitively" do
        expect(result[:data].pluck(:name)).to eq(["Charlie Org", "Bravo Org", "Alpha Org"])
      end
    end

    context "when ordering by a non-zero column index" do
      let(:multi_column_params) do
        {
          columns: {"0" => {name: "id"}, "1" => {name: "name"}},
          order: {"0" => {column: "1", dir: "desc"}},
          search: {value: nil}
        }
      end

      it "resolves the column referenced by order[:column]" do
        multi_result = datatable_class.new(base_relation, multi_column_params).as_json

        expect(multi_result[:data].pluck(:name)).to eq(["Charlie Org", "Bravo Org", "Alpha Org"])
      end
    end

    context "when ordering on a column with NULL values" do
      let(:order_by) { "display_name" }

      it "places NULLs last in ascending order" do
        asc_result = datatable_class.new(
          base_relation,
          datatable_params(order_by: "display_name", order_direction: "asc")
        ).as_json

        expect(asc_result[:data].pluck(:id)).to eq([alpha_org.id.to_s, bravo_org.id.to_s, nil_display_org.id.to_s])
      end

      it "places NULLs last in descending order" do
        desc_result = datatable_class.new(
          base_relation,
          datatable_params(order_by: "display_name", order_direction: "desc")
        ).as_json

        expect(desc_result[:data].pluck(:id)).to eq([bravo_org.id.to_s, alpha_org.id.to_s, nil_display_org.id.to_s])
      end
    end

    context "when order direction is missing or invalid" do
      let(:order_by) { "name" }

      it "defaults to ASC when dir is nil" do
        params[:order]["0"][:dir] = nil

        expect(result[:data].pluck(:name)).to eq(["Alpha Org", "Bravo Org", "Charlie Org"])
      end

      it "falls back to ASC for non-whitelisted directions" do
        params[:order]["0"][:dir] = "desc; DROP TABLE casa_orgs"

        expect(result[:data].pluck(:name)).to eq(["Alpha Org", "Bravo Org", "Charlie Org"])
      end
    end

    context "when the requested column is nil or not in ORDERABLE_FIELDS" do
      let(:order_direction) { "desc" }

      it "ignores unallowed column names and falls back to default ordering" do
        unsafe_params = datatable_params(order_by: "name; DROP TABLE casa_orgs", order_direction: "desc")
        unsafe_result = datatable_class.new(base_relation, unsafe_params).as_json

        expect(unsafe_result[:data].pluck(:id)).to eq([bravo_org.id.to_s, alpha_org.id.to_s, nil_display_org.id.to_s])
      end

      it "ignores nil column names and falls back to default ordering" do
        nil_column_params = datatable_params(order_by: nil, order_direction: "desc")
        nil_result = datatable_class.new(base_relation, nil_column_params).as_json

        expect(nil_result[:data].pluck(:id)).to eq([bravo_org.id.to_s, alpha_org.id.to_s, nil_display_org.id.to_s])
      end
    end
  end

  describe "search and filtering" do
    let!(:match_one) { create(:casa_org, name: "Portland Metro CASA", display_name: "Portland", twilio_enabled: true) }
    let!(:match_two) { create(:casa_org, name: "Portland Coastal CASA", display_name: "Astoria", twilio_enabled: false) }
    let!(:other_org) { create(:casa_org, name: "Seattle CASA", display_name: "Seattle", twilio_enabled: true) }
    let(:base_relation) { CasaOrg.where(id: [match_one.id, match_two.id, other_org.id]) }
    let(:result) { searchable_datatable_class.new(base_relation, params).as_json }

    context "when search_term matches a subset of records" do
      let(:search_term) { "portland" }

      it "filters records and updates recordsFiltered while keeping recordsTotal unchanged" do
        expect(result[:data].pluck(:id)).to eq([match_one.id.to_s, match_two.id.to_s])
        expect(result[:recordsFiltered]).to eq(2)
        expect(result[:recordsTotal]).to eq(3)
      end

      it "paginates within the filtered results" do
        paged_params = datatable_params(order_by: "id", page: 2, per_page: 1, search_term: "portland")
        paged_result = searchable_datatable_class.new(base_relation, paged_params).as_json

        expect(paged_result[:data].pluck(:id)).to eq([match_two.id.to_s])
        expect(paged_result[:recordsFiltered]).to eq(2)
        expect(paged_result[:recordsTotal]).to eq(3)
      end
    end

    context "when search_term is blank" do
      let(:search_term) { "" }

      it "returns all records" do
        expect(result[:recordsFiltered]).to eq(3)
        expect(result[:recordsTotal]).to eq(3)
      end
    end

    context "when additional_filters is omitted from params" do
      it "defaults additional_filters to an empty hash" do
        omitted_filters_result = searchable_datatable_class.new(base_relation, params.except(:additional_filters)).as_json

        expect(omitted_filters_result[:recordsFiltered]).to eq(3)
        expect(omitted_filters_result[:recordsTotal]).to eq(3)
      end
    end

    describe "bool_filter" do
      context "when a single option is selected" do
        let(:additional_filters) { {twilio_enabled: %w[true]} }

        it "yields to apply the single-value filter" do
          expect(result[:data].pluck(:id)).to eq([match_one.id.to_s, other_org.id.to_s])
          expect(result[:recordsFiltered]).to eq(2)
          expect(result[:recordsTotal]).to eq(3)
        end
      end

      context "when multiple options are selected" do
        let(:additional_filters) { {twilio_enabled: %w[true false]} }

        it "evaluates to TRUE and returns all records" do
          expect(result[:recordsFiltered]).to eq(3)
          expect(result[:recordsTotal]).to eq(3)
        end
      end

      context "when no options are selected" do
        let(:additional_filters) { {twilio_enabled: []} }

        it "evaluates to FALSE and returns no records" do
          expect(result[:data]).to be_empty
          expect(result[:recordsFiltered]).to eq(0)
          expect(result[:recordsTotal]).to eq(3)
        end
      end
    end
  end
end
