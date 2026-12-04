require "rails_helper"

RSpec.shared_examples "successful authentication" do |user_role|
  before do
    sign_in build(user_role)
  end

  it { is_expected.to be_successful }
end

RSpec.describe "/reports", type: :request do
  describe "GET #index" do
    subject do
      get reports_url
      response
    end

    context "while signed in as an admin" do
      include_examples "successful authentication", :casa_admin

      it "defaults end_date to organization-local Date.current around UTC midnight" do
        la_org = create(:casa_org, time_zone: "America/Los_Angeles")
        sign_in create(:casa_admin, casa_org: la_org)

        travel_to Time.utc(2026, 11, 25, 2, 0, 0) do # 2026-11-24 18:00 PST
          get reports_url

          expect(response).to be_successful
          expect(response.body).to include('name="report[end_date]"')
          expect(response.body).to include('value="2026-11-24"')
        end
      end
    end

    context "while signed in as a supervisor" do
      include_examples "successful authentication", :supervisor
    end

    context "while signed in as a volunteer" do
      before do
        sign_in build(:volunteer)
      end

      it { is_expected.not_to be_successful }
    end
  end

  describe "GET #export_emails" do
    before do
      sign_in build(:casa_admin)
    end

    it "renders a csv file to download" do
      get export_emails_url(format: :csv)

      expect(response).to be_successful
      expect(
        response.headers["Content-Disposition"]
      ).to include "attachment; filename=\"volunteers-emails-#{Time.current.strftime("%Y-%m-%d")}.csv"
    end
  end
end
