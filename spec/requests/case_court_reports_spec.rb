require "rails_helper"

RSpec.describe "/case_court_reports", type: :request do
  include DownloadHelpers

  let(:volunteer) { create(:volunteer, :with_cases_and_contacts, :with_assigned_supervisor) }

  before do
    sign_in volunteer
  end

  # case_court_reports#index
  describe "GET /case_court_reports" do
    context "as volunteer" do
      it "can view 'Generate Court Report' page", :aggregate_failures do
        get case_court_reports_path
        expect(response).to be_successful
        expect(assigns(:assigned_cases)).not_to be_empty
      end
    end

    context "as a supervisor" do
      let(:supervisor) { volunteer.supervisor }

      before do
        sign_in supervisor
      end

      it "can view the 'Generate Court Report' page", :aggregate_failures do
        get case_court_reports_path
        expect(response).to be_successful
        expect(assigns(:assigned_cases)).not_to be_empty
      end

      context "with no cases in the organization" do
        let(:supervisor) { create(:supervisor, casa_org: create(:casa_org)) }

        it "can view 'Generate Court Report page", :aggregate_failures do
          get case_court_reports_path
          expect(response).to be_successful
          expect(assigns(:assigned_cases)).to be_empty
        end
      end
    end
  end

  # case_court_reports#show
  describe "GET /case_court_reports/:id" do
    context "when a valid / existing case is sent" do
      subject(:request) do
        get case_court_report_path(casa_case.case_number, format: "docx")

        response
      end

      let(:casa_case) { volunteer.casa_cases.first }
      let(:case_number) { "#C-15-JV-24-191" }
      let(:report_bytes) { Rails.root.join("spec/fixtures/files/default_past_court_date_template.docx").binread }

      before do
        casa_case.update!(case_number: case_number)
        casa_case.court_reports.attach(
          io: StringIO.new(report_bytes), filename: "stored-report.docx"
        )
      end

      it "authorizes action" do
        expect_any_instance_of(CaseCourtReportsController).to receive(:authorize).with(CaseCourtReport).and_call_original
        request
      end

      it "send response as a .DOCX file" do
        expect(request.content_type).to eq Mime::Type.lookup_by_extension(:docx)
      end

      it "send response with a status :ok" do
        expect(request).to have_http_status(:ok)
      end

      it "sends the stored report bytes using the case number as the filename", :aggregate_failures do
        expect(request.body).to eq(report_bytes)
        expect(request.body.bytesize).to eq(casa_case.latest_court_report.blob.byte_size)
        expect(request.body).to start_with("PK\x03\x04".b)
        expect(request.headers["Content-Disposition"]).to include(
          %(attachment; filename="#{casa_case.case_number}.docx")
        )
      end
    end

    context "when the case belongs to someone else's caseload" do
      let(:other_case) { create(:casa_case, casa_org: volunteer.casa_org, case_number: "CINA-OTHER-1") }

      before do
        other_case.court_reports.attach(io: StringIO.new("secret"), filename: "stored-report.docx")
      end

      it "does not send an unassigned volunteer the stored report, and looks the same as a missing case", :aggregate_failures do
        get case_court_report_path(other_case.case_number, format: "docx")

        expect(response).to redirect_to(case_court_reports_path)
        expect(response.body).not_to include("secret")
        expect(flash[:alert]).to eq "Report #{other_case.case_number} is not found."
      end

      it "does not send a volunteer whose assignment was deactivated" do
        create(:case_assignment, casa_case: other_case, volunteer: volunteer, active: false)

        get case_court_report_path(other_case.case_number, format: "docx")

        expect(response).to redirect_to(case_court_reports_path)
      end

      it "still sends a supervisor in the same org the stored report" do
        sign_in create(:supervisor, casa_org: volunteer.casa_org)

        get case_court_report_path(other_case.case_number, format: "docx")

        expect(response).to have_http_status(:ok)
      end

      it "does not send a supervisor from another org the stored report" do
        sign_in create(:supervisor, casa_org: create(:casa_org))

        get case_court_report_path(other_case.case_number, format: "docx")

        expect(response).to redirect_to(case_court_reports_path)
      end
    end

    context "when an INVALID / non-existing case is sent" do
      let(:invalid_casa_case) { build_stubbed(:casa_case) }

      before do
        Capybara.current_driver = :selenium_chrome
        get case_court_report_path(invalid_casa_case.case_number, format: "docx")
      end

      it "redirects back to 'Generate Court Report' page", :aggregate_failures, :js do
        expect(response).to redirect_to(case_court_reports_path)
        expect(response.content_type).to eq "text/html; charset=utf-8"
      end

      it "shows correct flash message" do
        request
        expect(flash[:alert]).to eq "Report #{invalid_casa_case.case_number} is not found."
      end
    end
  end

  # case_court_reports#generate
  describe "POST /case_court_reports" do
    subject(:request) do
      post generate_case_court_reports_path, params: params, headers: {ACCEPT: "application/json"}

      response
    end

    let(:casa_case) { volunteer.casa_cases.first }
    let(:params) {
      {
        case_court_report: {
          case_number: casa_case.case_number.to_s,
          start_date: "January 1, 2020",
          end_date: "January 1, 2021"
        }
      }
    }

    it "authorizes action" do
      expect_any_instance_of(CaseCourtReportsController).to receive(:authorize).with(CaseCourtReport).and_call_original
      request
    end

    it "passes the empty-topic option to the report context" do
      params[:case_court_report][:include_empty_topics] = "1"
      context_builder = instance_double(CaseCourtReportContext, context: {})
      report = instance_double(CaseCourtReport, generate_to_string: "report")
      allow(CaseCourtReport).to receive(:new).and_return(report)
      allow_any_instance_of(CaseCourtReportsController).to receive(:save_report)
      expect(CaseCourtReportContext).to receive(:new)
        .with(hash_including(include_empty_topics: "1"))
        .and_return(context_builder)

      expect(request).to have_http_status(:ok)
    end

    context "when the case is not on the volunteer's caseload" do
      let(:other_case) { create(:casa_case, casa_org: volunteer.casa_org, case_number: "CINA-OTHER-2") }
      let(:missing_params) { {case_court_report: {case_number: "NO-SUCH-CASE", start_date: "January 1, 2020", end_date: "January 1, 2021"}} }
      let(:params) { {case_court_report: {case_number: other_case.case_number, start_date: "January 1, 2020", end_date: "January 1, 2021"}} }

      it "does not generate or store a report, and answers exactly like an unknown case number", :aggregate_failures do
        expect { request }.not_to change { other_case.court_reports.count }
        not_yours_status = response.status
        not_yours_body = response.parsed_body.slice("link", "status")

        post generate_case_court_reports_path, params: missing_params, headers: {ACCEPT: "application/json"}

        expect(response.status).to eq not_yours_status
        expect(response.parsed_body.slice("link", "status")).to eq not_yours_body
        expect(not_yours_status).to eq 404
      end

      it "does not let a previously unassigned volunteer replace the case's latest report" do
        create(:case_assignment, casa_case: other_case, volunteer: volunteer, active: false)

        expect { request }.not_to change { other_case.court_reports.count }
        expect(response).to have_http_status(:not_found)
      end
    end

    context "when no custom template is set" do
      it "sends response as a JSON string", :aggregate_failures do
        expect(request.content_type).to eq("application/json; charset=utf-8")
        expect(request.parsed_body).to be_a(ActiveSupport::HashWithIndifferentAccess)
      end

      it "has keys ['link', 'status'] in JSON string", :aggregate_failures do
        body_hash = request.parsed_body

        expect(body_hash).to have_key "link"
        expect(body_hash).to have_key "status"
      end

      it "sends response with status :ok" do
        expect(request).to have_http_status(:ok)
      end

      it "contains a link ending with .DOCX extension" do
        expect(request.parsed_body["link"]).to end_with(".docx")
      end

      it "uses the default template" do
        get request.parsed_body["link"]

        docx_response = Docx::Document.open(StringIO.new(response.body))

        expect(header_text(docx_response)).to include("YOUR CASA ORG’S NUMBER")
      end
    end

    context "when a custom template is set" do
      before do
        stub_twilio
        volunteer.casa_org.court_report_template.attach(io: File.new(Rails.root.join("app/documents/templates/montgomery_report_template.docx")), filename: "montgomery_report_template.docx")
      end

      it "uses the custom template" do
        get request.parsed_body["link"]
        followed_link_response = response

        docx_response = Docx::Document.open(StringIO.new(followed_link_response.body))

        expect(docx_response.paragraphs.map(&:to_s)).to include("Did you forget to enter your court orders?")
      end
    end

    context "with date filtering" do
      let(:casa_case) { volunteer.casa_cases.first }
      let!(:contact_in_range) do
        create(:case_contact, casa_case: casa_case, occurred_at: Date.new(2025, 10, 10))
      end
      let!(:contact_out_of_range) do
        create(:case_contact, casa_case: casa_case, occurred_at: Date.new(2024, 10, 30))
      end
      let(:params) {
        {
          case_court_report: {
            case_number: casa_case.case_number.to_s,
            start_date: "2025-10-01",
            end_date: "2025-10-23"
          }
        }
      }

      it "includes contacts within the date range in the generated report" do
        post generate_case_court_reports_path, params: params, headers: {ACCEPT: "application/json"}
        get response.parsed_body["link"]
        docx_response = Docx::Document.open(StringIO.new(response.body))
        # The contact dates are in table cells, so we need to extract them specifically.
        table_texts = docx_response.tables.flat_map { |table| table.rows.flat_map { |row| row.cells.map(&:text) } }

        expect(table_texts.join(" ")).to include(contact_in_range.occurred_at.strftime("%-m/%-d"))
      end

      it "does not include contacts outside the date range in the generated report" do
        post generate_case_court_reports_path, params: params, headers: {ACCEPT: "application/json"}
        get response.parsed_body["link"]
        docx_response = Docx::Document.open(StringIO.new(response.body))
        table_texts = docx_response.tables.flat_map { |table| table.rows.flat_map { |row| row.cells.map(&:text) } }

        expect(table_texts.join(" ")).not_to include(contact_out_of_range.occurred_at.strftime("%-m/%-d"))
      end
    end

    context "when user timezone" do
      let(:server_time) { Time.zone.parse("2020-12-31 23:00:00") }
      let(:user_different_timezone) do
        ActiveSupport::TimeZone["Tokyo"]
      end
      let(:params) { {case_court_report: {case_number: casa_case.case_number.to_s}, time_zone: "Tokyo"} }

      before do
        travel_to server_time
      end

      it "is different than server" do
        get request.parsed_body["link"]
        followed_link_response = response

        docx_response = Docx::Document.open(StringIO.new(followed_link_response.body))

        expect(docx_response.paragraphs.map(&:to_s))
          .to include("Date Written: #{I18n.l(user_different_timezone.at(server_time)
            .to_date, format: :full, default: nil)}")
      end
    end

    context "when an INVALID / non-existing case is sent" do
      let(:casa_case) { build_stubbed(:casa_case) }

      it "sends response as a JSON string", :aggregate_failures do
        expect(request.content_type).to eq("application/json; charset=utf-8")
        expect(request.parsed_body).to be_a(ActiveSupport::HashWithIndifferentAccess)
      end

      it "has keys ['link','status','error_messages'] in JSON string", :aggregate_failures do
        body_hash = request.parsed_body

        expect(body_hash).to have_key "link"
        expect(body_hash).to have_key "status"
        expect(body_hash).to have_key "error_messages"
      end

      it "sends response with status :not_found" do
        expect(request).to have_http_status(:not_found)
      end

      it "contains a empty link" do
        expect(request.parsed_body["link"].length).to be 0
      end

      # TODO: Fix controller to have the error message actually get the param with `case_params[:case_number]`
      it "shows correct error messages" do
        expect(request.parsed_body["error_messages"]).to include("Report  is not found")
      end
    end

    context "when the case is invalid, so the report cannot be saved" do
      before do
        casa_case.update_column(:date_in_care, 1.year.from_now)
      end

      it { is_expected.to have_http_status(:unprocessable_content) }

      it "does not return a download link or store a report", :aggregate_failures do
        expect { request }.not_to change { casa_case.court_reports.count }
        expect(response.parsed_body["link"]).to be_blank
      end

      it "says what is wrong with the case" do
        expect(request.parsed_body["error_messages"]).to include("Date in Care cannot be a future date")
      end
    end

    context "when zip report fails" do
      before do
        expect_any_instance_of(CaseCourtReportsController).to receive(:save_report).and_raise Zip::Error.new
      end

      it { is_expected.to have_http_status(:not_found) }

      it "shows the correct error message" do
        expect(request.parsed_body["error_messages"]).to include("Template is not found")
      end
    end

    context "when an unpredictable error occurs" do
      let(:error) { NoMethodError.new("undefined method 'parse' for class CGI") }

      before do
        allow(Bugsnag).to receive(:notify).and_call_original
        expect_any_instance_of(CaseCourtReportsController).to receive(:save_report).and_raise error
      end

      it { is_expected.to have_http_status(:unprocessable_content) }

      it "shows a generic error message" do
        expect(request.parsed_body["error_messages"]).to include(CaseCourtReportsController::GENERATION_FAILED_MESSAGE)
      end

      it "does not leak the exception to the user" do
        expect(request.parsed_body["error_messages"]).not_to include("undefined method")
      end

      it "reports the exception to Bugsnag" do
        request

        expect(Bugsnag).to have_received(:notify).with(error)
      end
    end

    context "when the page's authenticity token is stale" do
      around do |example|
        ActionController::Base.allow_forgery_protection = true
        example.run
      ensure
        ActionController::Base.allow_forgery_protection = false
      end

      let(:params) { super().merge(authenticity_token: "stale") }

      it { is_expected.to have_http_status(:unprocessable_content) }

      it "asks the user to reload the page", :aggregate_failures do
        expect(request.content_type).to eq("application/json; charset=utf-8")
        expect(request.parsed_body["error_messages"]).to include("Your page expired. Please reload the page and try again.")
      end

      it "does not generate a report" do
        expect_any_instance_of(CaseCourtReportsController).not_to receive(:save_report)
        request
      end
    end
  end
end
