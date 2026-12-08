# Helpers for the public landing page (layouts/landing).
module LandingHelper
  FEATURED_ORGANIZATIONS = [
    "Anne Arundel County CASA, Inc.",
    "Voices for Children Montgomery",
    "Southeast Nebraska CASA"
  ].freeze

  def landing_organization_cards(organizations_with_logos)
    casa_logo = "/#{CasaOrg::CASA_DEFAULT_LOGO.basename}"
    featured = FEATURED_ORGANIZATIONS.index_by { |name| landing_organization_key(name) }
    cards = organizations_with_logos.map do |org|
      featured_name = featured.delete(landing_organization_key(org.display_name))
      featured_name ? [featured_name, casa_logo] : [org.display_name, org.logo]
    end
    cards + featured.values.map { |name| [name, casa_logo] }
  end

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

  private

  def landing_organization_key(name)
    name.to_s.parameterize.delete_suffix("-inc")
  end
end
