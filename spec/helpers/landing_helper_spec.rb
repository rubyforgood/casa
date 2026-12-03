require "rails_helper"

RSpec.describe LandingHelper, type: :helper do
  # Minimal RIFF/WebP headers: webp_dimensions only reads the first 30 bytes.
  def webp_file(chunk, payload)
    body = "WEBP".b + chunk.b + [payload.bytesize].pack("V") + payload.b
    file = Tempfile.new(["landing", ".webp"], binmode: true)
    file.write("RIFF".b + [body.bytesize].pack("V") + body)
    file.flush
    file
  end

  describe ".webp_dimensions" do
    it "reads a lossy (VP8) header" do
      payload = "\x00\x00\x00".b + "\x9d\x01\x2a".b + [1234, 567].pack("v2") + ("\x00" * 10).b
      expect(described_class.webp_dimensions(webp_file("VP8 ", payload).path)).to eq([1234, 567])
    end

    it "reads a lossless (VP8L) header" do
      bits = (1234 - 1) | ((567 - 1) << 14)
      payload = "\x2f".b + [bits].pack("V") + ("\x00" * 10).b
      expect(described_class.webp_dimensions(webp_file("VP8L", payload).path)).to eq([1234, 567])
    end

    it "reads an extended (VP8X) header" do
      canvas = [2399].pack("V")[0, 3] + [1599].pack("V")[0, 3]
      payload = "\x10\x00\x00\x00".b + canvas + ("\x00" * 10).b
      expect(described_class.webp_dimensions(webp_file("VP8X", payload).path)).to eq([2400, 1600])
    end

    it "rejects a file that is not a WebP" do
      file = Tempfile.new(["landing", ".webp"])
      file.write("GIF89a" + ("\x00" * 40))
      file.flush
      expect { described_class.webp_dimensions(file.path) }.to raise_error(ArgumentError, /not a WebP/)
    end
  end

  describe "#landing_photo_tag" do
    let(:catalog) do
      {"mentor" => {widths: [800, 1600, 2400], width: 2400, height: 1600, fallback: "landing/photos/mentor-1600.webp"}}
    end

    before do
      allow(described_class).to receive(:photo_catalog).and_return(catalog)
      # The fake photos are not in the asset pipeline; resolve them like an undigested asset.
      allow(helper).to receive(:compute_asset_path) { |source, _options = {}| "/assets/#{source}" }
    end

    it "renders a lazy responsive image with its intrinsic size" do
      html = Capybara.string(helper.landing_photo_tag("mentor", alt: "A mentor and a teen", sizes: "50vw", class: "rounded-2xl"))
      img = html.find("img")

      expect(img[:alt]).to eq("A mentor and a teen")
      expect(img[:src]).to include("mentor-1600")
      expect(img[:srcset]).to include("mentor-800", "800w", "mentor-1600", "1600w", "mentor-2400", "2400w")
      expect(img[:sizes]).to eq("50vw")
      expect([img[:width], img[:height]]).to eq(%w[2400 1600])
      expect(img[:loading]).to eq("lazy")
      expect(img[:fetchpriority]).to be_nil
      expect(img[:class]).to eq("rounded-2xl")
    end

    it "loads the hero image eagerly at high priority" do
      img = Capybara.string(helper.landing_photo_tag("mentor", alt: "", priority: true)).find("img", visible: :all)

      expect(img[:loading]).to eq("eager")
      expect(img[:fetchpriority]).to eq("high")
    end

    it "raises for an unknown photo" do
      expect { helper.landing_photo_tag("missing", alt: "") }.to raise_error(ArgumentError, /unknown landing photo/)
    end

    it "builds a matching preload link" do
      link = Capybara.string(helper.landing_photo_preload_tag("mentor", sizes: "50vw")).find("link", visible: :all)

      expect(link[:rel]).to eq("preload")
      expect(link[:imagesrcset]).to include("800w", "1600w", "2400w")
      expect(link[:imagesizes]).to eq("50vw")
    end
  end

  describe "#landing_structured_data_tag" do
    it "emits schema.org JSON that cannot break out of the script element" do
      html = helper.landing_structured_data_tag
      json = html[%r{<script type="application/ld\+json">(.*)</script>}m, 1]

      expect(JSON.parse(json)).to include("@type" => "SoftwareApplication", "name" => "CASA Volunteer Tracker")
      expect(json).not_to include("</")
    end
  end
end
