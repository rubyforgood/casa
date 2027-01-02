require "rails_helper"

RSpec.describe Api::V1::SessionBlueprint do
  let(:user) { create(:volunteer) }

  it "serializes user information" do
    result = JSON.parse(described_class.render(user))

    expect(result.fetch("user")).to include(
      "id" => user.id,
      "display_name" => user.display_name,
      "email" => user.email
    )

    expect(result.fetch("user")).to include(
      "token_expires_at",
      "refresh_token_expires_at"
    )
  end

  it "returns valid authentication tokens" do
    result = JSON.parse(described_class.render(user))
    credential = user.api_credential.reload

    expect(credential.authenticate_api_token(result.fetch("api_token"))).to be true
    expect(credential.authenticate_refresh_token(result.fetch("refresh_token"))).to be true
  end

  it "sets refresh token expiration to 30 days by default" do
    described_class.render(user)

    expect(user.api_credential.reload.refresh_token_expires_at)
      .to be_within(1.minute).of(30.days.from_now)
  end

  it "sets refresh token expiration to one year when remember me is enabled" do
    described_class.render(user, remember_me: true)

    expect(user.api_credential.reload.refresh_token_expires_at)
      .to be_within(1.minute).of(1.year.from_now)
  end

  it "reports the new token's expiry, not the previous one" do
    user = create(:volunteer)
    user.api_credential.update_column(:token_expires_at, 1.day.ago)

    result = JSON.parse(described_class.render(user))

    expect(Time.zone.parse(result.dig("user", "token_expires_at"))).to be_future
  end
end
