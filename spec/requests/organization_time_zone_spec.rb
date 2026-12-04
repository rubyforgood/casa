require "rails_helper"

RSpec.describe "Request-level organization timezone context", type: :request do
  let(:kolkata_org) { create(:casa_org, time_zone: "Asia/Kolkata") }
  let(:new_york_org) { create(:casa_org, time_zone: "America/New_York") }
  let(:la_org) { create(:casa_org, time_zone: "America/Los_Angeles") }

  around do |example|
    Time.use_zone("UTC", &example)
  end

  describe "tenant requests" do
    it "executes with organization timezone in Asia/Kolkata (+05:30 offset)" do
      admin = create(:casa_admin, casa_org: kolkata_org)
      sign_in admin

      captured_zone = nil
      captured_offset = nil

      allow_any_instance_of(DashboardController).to receive(:show).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        captured_offset = Time.current.formatted_offset
        m.call(*args)
      end

      get root_url

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("Asia/Kolkata")
      expect(captured_offset).to eq("+05:30")
    end

    it "executes with organization timezone in America/New_York (-04:00 or -05:00 offset)" do
      admin = create(:casa_admin, casa_org: new_york_org)
      sign_in admin

      captured_zone = nil
      captured_offset = nil

      allow_any_instance_of(DashboardController).to receive(:show).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        captured_offset = Time.current.formatted_offset
        m.call(*args)
      end

      get root_url

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("America/New_York")
      expect(captured_offset).to be_in(["-04:00", "-05:00"])
    end
  end

  describe "tenant requests with unconfigured or invalid organization timezone" do
    it "falls back safely to America/New_York when organization timezone is nil" do
      org = create(:casa_org)
      admin = create(:casa_admin, casa_org: org)
      sign_in admin

      allow_any_instance_of(CasaOrg).to receive(:time_zone).and_return(nil)

      captured_zone = nil

      allow_any_instance_of(DashboardController).to receive(:show).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        m.call(*args)
      end

      expect(Time.zone.name).to eq("UTC")

      get root_url

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("America/New_York")
      expect(Time.zone.name).to eq("UTC")
    end

    it "falls back safely to America/New_York when organization timezone is an invalid identifier" do
      org = create(:casa_org)
      admin = create(:casa_admin, casa_org: org)
      sign_in admin

      allow_any_instance_of(CasaOrg).to receive(:time_zone).and_return("Invalid/Unknown_Zone")

      captured_zone = nil

      allow_any_instance_of(DashboardController).to receive(:show).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        m.call(*args)
      end

      expect(Time.zone.name).to eq("UTC")

      get root_url

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("America/New_York")
      expect(Time.zone.name).to eq("UTC")
    end
  end

  describe "requests without an organization" do
    it "falls back safely to America/New_York for public/unauthenticated requests" do
      captured_zone = nil

      allow_any_instance_of(Devise::SessionsController).to receive(:new).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        m.call(*args)
      end

      get new_user_session_path

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("America/New_York")
    end

    it "falls back safely to America/New_York for unauthenticated AllCasaAdmin requests" do
      captured_zone = nil

      allow_any_instance_of(AllCasaAdmins::SessionsController).to receive(:new).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        m.call(*args)
      end

      get new_all_casa_admin_session_path

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("America/New_York")
    end

    it "falls back safely to America/New_York for authenticated AllCasaAdmin requests" do
      admin = create(:all_casa_admin)
      sign_in admin

      captured_zone = nil

      allow_any_instance_of(AllCasaAdmins::DashboardController).to receive(:show).and_wrap_original do |m, *args|
        captured_zone = Time.zone.name
        m.call(*args)
      end

      get authenticated_all_casa_admin_root_path

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("America/New_York")
    end
  end

  describe "browser timezone preference independence" do
    it "keeps business time in organization zone while preserving browser display time formatting" do
      admin = create(:casa_admin, casa_org: kolkata_org)
      sign_in admin

      cookies[:browser_time_zone] = "Pacific/Honolulu"

      captured_zone = nil
      captured_display_time = nil
      captured_browser_tz = nil
      test_timestamp = Time.utc(2026, 6, 1, 12, 0, 0)

      allow_any_instance_of(DashboardController).to receive(:show).and_wrap_original do |m, *args|
        controller = m.receiver
        captured_zone = Time.zone.name
        captured_browser_tz = controller.browser_time_zone.name
        captured_display_time = controller.to_user_timezone(test_timestamp)
        m.call(*args)
      end

      get root_url

      expect(response).to have_http_status(:ok)
      expect(captured_zone).to eq("Asia/Kolkata")
      expect(captured_browser_tz).to eq("Hawaii")
      expect(captured_display_time.time_zone.name).to eq("Hawaii")
      expect(captured_display_time.formatted_offset).to eq("-10:00")
      expect(captured_display_time.hour).to eq(2) # 12:00 UTC - 10h = 02:00 HST
    end
  end

  describe "timezone restoration" do
    it "restores previous Time.zone after a successful request completes" do
      admin = create(:casa_admin, casa_org: kolkata_org)
      sign_in admin

      expect(Time.zone.name).to eq("UTC")

      get root_url

      expect(response).to have_http_status(:ok)
      expect(Time.zone.name).to eq("UTC")
    end

    it "restores previous Time.zone when an unhandled exception is raised" do
      admin = create(:casa_admin, casa_org: kolkata_org)
      sign_in admin

      allow_any_instance_of(DashboardController).to receive(:show).and_raise(StandardError, "simulated error")

      expect(Time.zone.name).to eq("UTC")
      expect { get root_url }.to raise_error(StandardError, "simulated error")
      expect(Time.zone.name).to eq("UTC")
    end

    it "restores previous Time.zone when an exception is handled by rescue_from" do
      admin = create(:casa_admin, casa_org: kolkata_org)
      sign_in admin

      allow_any_instance_of(DashboardController).to receive(:show).and_raise(ActiveRecord::RecordNotFound)

      expect(Time.zone.name).to eq("UTC")
      get root_url
      expect(response).to have_http_status(:not_found)
      expect(Time.zone.name).to eq("UTC")
    end
  end

  describe "cross-request isolation" do
    it "isolates timezone context across sequential requests with different organizations" do
      admin_kolkata = create(:casa_admin, casa_org: kolkata_org)
      admin_la = create(:casa_admin, casa_org: la_org)

      captured_zones = []

      allow_any_instance_of(DashboardController).to receive(:show).and_wrap_original do |m, *args|
        captured_zones << Time.zone.name
        m.call(*args)
      end

      # Request 1: Org A (Asia/Kolkata)
      sign_in admin_kolkata
      get root_url
      expect(response).to have_http_status(:ok)
      expect(Time.zone.name).to eq("UTC")

      # Request 2: Org B (America/Los_Angeles)
      sign_out admin_kolkata
      sign_in admin_la
      get root_url
      expect(response).to have_http_status(:ok)
      expect(Time.zone.name).to eq("UTC")

      # Request 3: Unauthenticated public request
      sign_out admin_la
      allow_any_instance_of(Devise::SessionsController).to receive(:new).and_wrap_original do |m, *args|
        captured_zones << Time.zone.name
        m.call(*args)
      end
      get new_user_session_path
      expect(response).to have_http_status(:ok)
      expect(Time.zone.name).to eq("UTC")

      expect(captured_zones).to eq(["Asia/Kolkata", "America/Los_Angeles", "America/New_York"])
      expect(Time.zone.name).to eq("UTC")
    end
  end
end
