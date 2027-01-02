require "rails_helper"

RSpec.describe MetricsHelper, type: :helper do
  describe "#nice_ceiling" do
    it "uses a minimum of five for empty and small counts" do
      [0, 1, 5].each { |value| expect(helper.send(:nice_ceiling, value)).to eq(5) }
    end

    it "keeps exact boundaries and rounds up between them" do
      {6 => 10, 10 => 10, 11 => 20, 20 => 20, 21 => 25, 25 => 25, 26 => 50}.each do |value, expected|
        expect(helper.send(:nice_ceiling, value)).to eq(expected)
      end
    end

    it "scales the same way for large counts" do
      expect(helper.send(:nice_ceiling, 23_456)).to eq(25_000)
      expect(helper.send(:nice_ceiling, 60_000)).to eq(100_000)
    end
  end

  describe "#heat_color and #heat_ink" do
    it "uses neutral colors for zero counts or a zero maximum" do
      [[0, 10], [0, 0], [5, 0]].each do |count, max|
        expect(helper.send(:heat_color, count, max)).to eq("#f8fafc")
        expect(helper.send(:heat_ink, count, max)).to eq("#334155")
      end
    end

    it "uses the darkest fill and light text at the maximum" do
      expect(helper.send(:heat_color, 10, 10)).to eq(MetricsHelper::HEATMAP_RAMP.last)
      expect(helper.send(:heat_ink, 10, 10)).to eq("#ffffff")
    end

    it "switches to light text only above 55 percent" do
      expect(helper.send(:heat_ink, 55, 100)).to eq("#334155")
      expect(helper.send(:heat_ink, 56, 100)).to eq("#ffffff")
    end
  end

  describe "#metric_legend" do
    it "cycles series colors and dash patterns when the palette runs out" do
      colors = MetricsHelper::SERIES_COLORS
      dashes = MetricsHelper::SERIES_DASH
      series = Array.new(colors.size + 2) { |i| {name: "Series #{i}"} }
      lines = Nokogiri::HTML.fragment(helper.metric_legend(series)).css("svg line")

      expect(lines.pluck("stroke")).to eq(colors + colors.first(2))
      expect(lines.map { |line| line["stroke-dasharray"].to_s }).to eq(dashes + dashes.first(2))
    end
  end

  describe "#metric_line_chart" do
    def chart(labels, series)
      html = helper.metric_line_chart("contacts", labels, series, title: "Contacts", desc: "Monthly totals")
      Nokogiri::HTML.fragment(html)
    end

    it "keeps an accessible title and description with no series" do
      doc = chart(%w[Oct Nov], [])
      svg = doc.at_css("svg")
      expect(svg["role"]).to eq("img")
      expect(svg["aria-labelledby"]).to eq("contacts-t contacts-d")
      expect(svg.at_css("title#contacts-t").text).to eq("Contacts")
      expect(svg.at_css("desc#contacts-d").text).to eq("Monthly totals")
      expect(svg.css("polyline")).to be_empty
    end

    it "places every point on the baseline for an all-zero series" do
      doc = chart(%w[Oct Nov Dec], [{name: "Calls", data: [0, 0, 0]}])
      config = JSON.parse(doc.at_css("[data-chart-hover-config-value]")["data-chart-hover-config-value"])
      expect(config["series"].first["ys"]).to eq(Array.new(3, config["plotBottom"]))
      expect(doc.css("svg g title").size).to eq(3)
    end

    it "plots a single point with finite coordinates and a label" do
      doc = chart(["Dec"], [{name: "Calls", data: [4]}])
      expect(doc.css("svg g title").map(&:text)).to eq(["Calls, Dec (month to date): 4"])
      marker = doc.at_css("svg g circle")
      expect(Float(marker["cx"])).to be_finite
      expect(Float(marker["cy"])).to be_finite
    end
  end

  describe "#metric_data_table" do
    let(:labels) { %w[Oct Nov] }
    let(:series) { [{name: "Contacts", data: [12, 18]}, {name: "Volunteers", data: [4, 6]}] }

    it "aligns the month rows and series columns without a footer" do
      doc = Nokogiri::HTML.fragment(helper.metric_data_table(labels, series, caption: "Monthly totals"))

      expect(doc.at_css("table caption").text).to eq("Monthly totals")
      expect(doc.css("thead th").map(&:text)).to eq(%w[Month Contacts Volunteers])
      rows = doc.css("tbody tr").map { |row| row.css("th, td").map(&:text) }
      expect(rows).to eq([%w[Oct 12 4], ["Nov (month to date)", "18", "6"]])
      expect(doc.css("tfoot, p")).to be_empty
    end

    it "includes the provided footer and footnote with a blank caption" do
      html = helper.metric_data_table(labels, series, caption: nil,
        foot: {label: "Total", cells: [30, 10]}, footnote: "Current month figures are partial.")
      doc = Nokogiri::HTML.fragment(html)

      expect(doc.at_css("caption").text).to be_empty
      expect(doc.at_css("tfoot th").text).to eq("Total")
      expect(doc.css("tfoot td").map(&:text)).to eq(%w[30 10])
      expect(doc.at_css("p").text).to eq("Current month figures are partial.")
    end
  end
end
