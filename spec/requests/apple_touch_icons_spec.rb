require "rails_helper"

RSpec.describe "Apple touch icons", type: :request do
  it "serves /apple-touch-icon.png as a PNG" do
    get "/apple-touch-icon.png"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")
  end

  it "serves /apple-touch-icon-precomposed.png as a PNG" do
    get "/apple-touch-icon-precomposed.png"

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq("image/png")
  end
end
