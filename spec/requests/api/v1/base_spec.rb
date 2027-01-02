require "rails_helper"

RSpec.describe "Base Controller", type: :request do
  before do
    base_controller = Class.new(Api::V1::BaseController) do
      def index
        render json: {message: "Successfully autenticated"}
      end
    end
    stub_const("BaseController", base_controller)
    Rails.application.routes.disable_clear_and_finalize = true
    Rails.application.routes.draw do
      get "/index", to: "base#index"
    end
  end

  after { Rails.application.reload_routes! }

  # test authenticate_user! works
  describe "GET #index" do
    let(:user) { create(:volunteer) }
    # The factory adds a second credential on top of the one the model creates; keep just one.
    let(:credential) do
      ApiCredential.where(user: user).delete_all
      create(:api_credential, user: user)
    end
    let!(:api_token) { credential.return_new_api_token![:api_token] }

    def get_index(token: api_token)
      get "/index", headers: {"Authorization" => "Token token=#{token}, email=#{user.email}"}
    end

    it "accepts an unexpired token" do
      get_index
      expect(response).to have_http_status(:ok)
    end

    it "rejects an expired token" do
      travel_to(8.hours.from_now) { get_index }
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a token with no expiry time" do
      credential.update_column(:token_expires_at, nil)
      get_index
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a revoked token" do
      credential.revoke_api_token
      get_index
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a user without API credentials" do
      credential.destroy
      get_index
      expect(response).to have_http_status(:unauthorized)
    end

    it "rejects a request without an Authorization header" do
      get "/index"
      expect(response).to have_http_status(:unauthorized)
    end

    it "returns http unauthorized if invalid token" do
      get "/index", headers: {"Authorization" => "Token token=, email=#{user.email}"}
      expect(response).to have_http_status(:unauthorized)
      expect(response.body).to eq({message: "Incorrect email or password."}.to_json)
    end
  end
end
