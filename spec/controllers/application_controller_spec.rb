require "rails_helper"
require "support/stubbed_requests/webmock_helper"

RSpec.describe ApplicationController, type: :controller do
  let(:volunteer) { create(:volunteer) }

  controller do
    skip_after_action :verify_policy_scoped # TODO: index should call policy_scope; remove this skip once it does

    def index
      render plain: "hello there..."
    end

    # input => array of urls
    # output => hash of valid short urls {id => short url/nil}
    def handle_short_url(url_list)
      super
    end

    def store_referring_location
      super
    end

    def return_to_referer
      skip_authorization
      redirect_back_to_referer(fallback_location: "/case_contacts")
    end

    def not_authorized_error
      raise Pundit::NotAuthorizedError
    end

    def unknown_organization
      raise Organizational::UnknownOrganization
    end

    def missing_record
      raise ActiveRecord::RecordNotFound
    end
  end

  before do
    # authorize user
    # sign in as an admin
    allow(controller).to receive(:authenticate_user!).and_return(true)
    allow(controller).to receive(:current_user).and_return(volunteer)
    @short_io_stub = WebMockHelper.short_io_stub_sms
    @short_io_error_stub = WebMockHelper.short_io_error_stub
  end

  describe "#index" do
    it "does not store URL path for POST" do
      path = "/index"
      session_key = "user_return_to"
      routes.draw { post "index" => "anonymous#index" }
      post :index
      expect(session[session_key]).not_to eq path
      expect(session[session_key]).to be_nil
    end
  end

  describe "handle_short_url" do
    it "returns a hash of shortened urls" do
      input_list = ["www.clubpenguin.com", "www.miniclip.com"]
      output_hash = controller.handle_short_url(input_list)
      expect(output_hash[0]).to eq("https://42ni.short.gy/jzTwdF")
      expect(output_hash[1]).to eq("https://42ni.short.gy/jzTwdF")
      expect(output_hash.length).to eq(2)
      expect(@short_io_stub).to have_been_requested.times(2)
    end

    it "returns a hash with a mix of valid/invalid short urls" do
      input_list = ["www.clubpenguin.com", "www.badrequest.com", "www.miniclip.com"]
      output_hash = controller.handle_short_url(input_list)
      expect(output_hash[1]).to eq(nil)
      expect(output_hash.length).to eq(3)
      expect(@short_io_stub).to have_been_requested.times(3)
      expect(@short_io_error_stub).to have_been_requested.times(1)
    end
  end

  describe "Raise error:" do
    it "redirects to root_url if rescued Pundit::NotAuthorizedError" do
      routes.draw { get :not_authorized_error, to: "anonymous#not_authorized_error" }
      get :not_authorized_error
      expect(response).to redirect_to(root_url)
    end

    it "redirects to root_url if rescued Organizational::UnknownOrganization" do
      routes.draw { get :unknown_organization, to: "anonymous#unknown_organization" }
      get :unknown_organization
      expect(response).to redirect_to(root_url)
    end
  end

  describe "rescue_from ActiveRecord::RecordNotFound" do
    before do
      routes.draw { get :missing_record, to: "anonymous#missing_record" }
    end

    it "renders the static 404 page for HTML requests" do
      get :missing_record
      expect(response).to have_http_status(:not_found)
      expect(response.body).to eq(Rails.public_path.join("404.html").read)
    end

    it "renders a JSON error for JSON requests" do
      get :missing_record, format: :json
      expect(response).to have_http_status(:not_found)
      expect(response.parsed_body).to eq("error" => "Record not found")
    end
  end

  describe "After signin path" do
    it "is equal to initial path" do
      routes.draw { get :index, to: "anonymous#index" }
      get :index
      path = controller.after_sign_in_path_for(volunteer)
      expect(path).to eq("/index")
    end
  end

  describe "After signout path" do
    it "is equal to new_all_casa_admin_session_path" do
      path = controller.after_sign_out_path_for(:all_casa_admin)
      expect(path).to eq(new_all_casa_admin_session_path)
    end

    it "is equal to root_path" do
      path = controller.after_sign_out_path_for(volunteer)
      expect(path).to eq(root_path)
    end
  end

  describe "sms acct creation notice" do
    it "sms status is blank" do
      expect(controller.send(:sms_acct_creation_notice, "admin", "blank")).to eq("New admin created successfully.")
    end

    it "sms status is error" do
      expect(controller.send(:sms_acct_creation_notice, "admin", "error")).to eq("New admin created successfully. SMS not sent. Error: .")
    end

    it "sms status is sent" do
      expect(controller.send(:sms_acct_creation_notice, "admin", "sent")).to eq("New admin created successfully. SMS has been sent!")
    end
  end

  describe "#store_referring_location" do
    it "stores referring location in session if referer is present and not sign in page" do
      request.env["HTTP_REFERER"] = "http://test.host/case_contacts"
      controller.store_referring_location
      expect(session[:return_to]).to eq("http://test.host/case_contacts")
    end

    it "does not store referring location if referer is sign in page" do
      request.env["HTTP_REFERER"] = "http://test.host/users/sign_in"
      controller.store_referring_location
      expect(session[:return_to]).to be_nil
    end

    it "clears a previously stored location if referer is another site" do
      session[:return_to] = "http://test.host/casa_cases/1"
      request.env["HTTP_REFERER"] = "https://www.google.com/"
      controller.store_referring_location
      expect(session[:return_to]).to be_nil
    end

    it "keeps the stored location when ignore_referer is set" do
      session[:return_to] = "http://test.host/casa_cases/1"
      request.env["HTTP_REFERER"] = "https://www.google.com/"
      controller.params[:ignore_referer] = true
      controller.store_referring_location
      expect(session[:return_to]).to eq("http://test.host/casa_cases/1")
    end

    it "does not store referring location if referer is not present" do
      request.env["HTTP_REFERER"] = nil
      controller.store_referring_location
      expect(session[:return_to]).to be_nil
    end
  end

  describe "#redirect_back_to_referer" do
    before { routes.draw { get :return_to_referer, to: "anonymous#return_to_referer" } }

    it "redirects to the stored location" do
      get :return_to_referer, session: {return_to: "http://test.host/casa_cases/1"}
      expect(response).to redirect_to("http://test.host/casa_cases/1")
    end

    it "uses the fallback when the session already holds another site's URL" do
      get :return_to_referer, session: {return_to: "https://www.google.com/"}
      expect(response).to redirect_to("/case_contacts")
    end
  end
end
