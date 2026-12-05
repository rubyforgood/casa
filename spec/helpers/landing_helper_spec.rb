require "rails_helper"

RSpec.describe LandingHelper, type: :helper do
  describe "#landing_structured_data_tag" do
    it "emits schema.org JSON that cannot break out of the script element" do
      html = helper.landing_structured_data_tag
      json = html[%r{<script type="application/ld\+json">(.*)</script>}m, 1]

      expect(JSON.parse(json)).to include("@type" => "SoftwareApplication", "name" => "CASA Hub")
      expect(json).not_to include("</")
    end
  end
end
