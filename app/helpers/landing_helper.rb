# Helpers for the public landing page (layouts/landing).
module LandingHelper
  # schema.org structured data for the landing page. Built here rather than in the layout because
  # it is JSON, not JavaScript: `to_json` escapes <, > and & (ActiveSupport's
  # escape_html_entities_in_json), so the payload cannot close the script element early.
  def landing_structured_data_tag
    data = {
      "@context" => "https://schema.org",
      "@type" => "SoftwareApplication",
      "name" => "CASA Hub",
      "applicationCategory" => "BusinessApplication",
      "operatingSystem" => "Web",
      "url" => root_url,
      "license" => "https://opensource.org/licenses/MIT",
      "publisher" => {"@type" => "Organization", "name" => "Ruby for Good", "url" => "https://rubyforgood.org/"}
    }
    tag.script(data.to_json.html_safe, type: "application/ld+json") # rubocop:disable Rails/OutputSafety
  end
end
