# Helpers for the public landing page (layouts/landing).
module LandingHelper
  PHOTO_DIR = "landing/photos".freeze

  # schema.org structured data for the landing page. Built here rather than in the layout because
  # it is JSON, not JavaScript: `to_json` escapes <, > and & (ActiveSupport's
  # escape_html_entities_in_json), so the payload cannot close the script element early.
  def landing_structured_data_tag
    data = {
      "@context" => "https://schema.org",
      "@type" => "SoftwareApplication",
      "name" => "CASA Volunteer Tracker",
      "applicationCategory" => "BusinessApplication",
      "operatingSystem" => "Web",
      "url" => root_url,
      "license" => "https://opensource.org/licenses/MIT",
      "publisher" => {"@type" => "Organization", "name" => "Ruby for Good", "url" => "https://rubyforgood.org/"}
    }
    tag.script(data.to_json.html_safe, type: "application/ld+json") # rubocop:disable Rails/OutputSafety
  end

  # A responsive <img> for a landing photo. `slug` names a set of WebP files
  # app/assets/images/landing/photos/<slug>-<width>.webp (800, 1600 and sometimes 2400 wide).
  # Emits srcset/sizes plus the intrinsic width and height, so the browser reserves the space
  # before the image loads (no layout shift). Below-the-fold photos lazy-load; pass
  # `priority: true` for the one hero image (eager, high fetch priority).
  #
  #   landing_photo_tag("mentor-teen-bench", alt: "A mentor and a teen talking on a bench",
  #     sizes: "(min-width: 1024px) 50vw, 100vw", class: "h-full w-full object-cover")
  def landing_photo_tag(slug, alt:, sizes: "100vw", priority: false, **options)
    photo = landing_photo(slug)
    options[:loading] = priority ? "eager" : "lazy"
    options[:decoding] = priority ? "sync" : "async"
    options[:fetchpriority] = "high" if priority
    image_tag(photo[:fallback],
      alt: alt,
      srcset: photo[:widths].to_h { |width| [landing_photo_path(slug, width), "#{width}w"] },
      sizes: sizes,
      width: photo[:width],
      height: photo[:height],
      **options)
  end

  # <link rel="preload"> for the hero photo, so it starts downloading before the CSS is parsed.
  # Use it in `content_for :head` with the same `sizes` as the matching landing_photo_tag.
  def landing_photo_preload_tag(slug, sizes: "100vw")
    photo = landing_photo(slug)
    tag.link(rel: "preload", as: "image", type: "image/webp", fetchpriority: "high",
      href: image_path(photo[:fallback]),
      imagesrcset: photo[:widths].map { |width| "#{image_path(landing_photo_path(slug, width))} #{width}w" }.join(", "),
      imagesizes: sizes)
  end

  private

  def landing_photo_path(slug, width)
    "#{PHOTO_DIR}/#{slug}-#{width}.webp"
  end

  def landing_photo(slug)
    LandingHelper.photo_catalog.fetch(slug) do
      raise ArgumentError, "unknown landing photo #{slug.inspect}; expected app/assets/images/#{PHOTO_DIR}/#{slug}-<width>.webp"
    end
  end

  class << self
    # { "slug" => {widths: [800, 1600, 2400], width:, height:, fallback: "landing/photos/slug-1600.webp"} }
    # Built from the files on disk; memoized outside development so new photos show up while
    # designing without a restart.
    def photo_catalog
      return build_photo_catalog if Rails.env.development?

      @photo_catalog ||= build_photo_catalog
    end

    def build_photo_catalog
      files = Rails.root.glob("app/assets/images/#{PHOTO_DIR}/*-*.webp").map(&:to_s)
      files.group_by { |file| File.basename(file)[/\A(.+)-\d+\.webp\z/, 1] }.except(nil).to_h do |slug, paths|
        widths = paths.map { |file| File.basename(file)[/-(\d+)\.webp\z/, 1].to_i }.sort
        largest = paths.max_by { |file| File.basename(file)[/-(\d+)\.webp\z/, 1].to_i }
        width, height = webp_dimensions(largest)
        fallback_width = widths.include?(1600) ? 1600 : widths.last
        [slug, {widths: widths, width: width, height: height, fallback: "#{PHOTO_DIR}/#{slug}-#{fallback_width}.webp"}]
      end
    end

    # Reads a WebP's pixel size from its RIFF header (lossy VP8, lossless VP8L or extended VP8X)
    # so no image library is needed at render time.
    def webp_dimensions(path)
      header = File.binread(path, 30)
      raise ArgumentError, "#{path} is not a WebP file" unless header[0, 4] == "RIFF" && header[8, 4] == "WEBP"

      case header[12, 4]
      when "VP8 " then header[26, 4].unpack("v2").map { |value| value & 0x3fff }
      when "VP8L"
        bits = header[21, 4].unpack1("V")
        [(bits & 0x3fff) + 1, ((bits >> 14) & 0x3fff) + 1]
      when "VP8X"
        bytes = header[24, 6].bytes
        [bytes[0] | (bytes[1] << 8) | (bytes[2] << 16), bytes[3] | (bytes[4] << 8) | (bytes[5] << 16)].map { |value| value + 1 }
      else raise ArgumentError, "#{path}: unsupported WebP chunk #{header[12, 4].inspect}"
      end
    end
  end
end
