# frozen_string_literal: true

require "fileutils"
require "yaml"

# The N+1 queries that existed when enforcement was turned on, in spec/prosopite_todo.yml. They do not
# fail the build; every other N+1 in app/ or lib/ does. The list only gets shorter: bin/prosopite_todo
# fails CI when an entry is no longer detected, or when a pull request adds one.
#
# An entry is one query run repeatedly from one file. Line numbers are left out so that unrelated
# edits do not invalidate it.
module ProsopiteTodo
  PATH = "spec/prosopite_todo.yml"
  SEEN_DIR = "tmp/prosopite"
  APP_FRAME = %r{\A(app|lib)/}
  HEADER = <<~TEXT
    # Known N+1 queries. Fix one, then delete its entry (or run bin/prosopite_todo prune).
    # Do not add entries: CI rejects them. See spec/support/prosopite_todo.rb.
  TEXT

  module_function

  # The entry for a Prosopite notification, or nil when no application code is in its call stack,
  # which means the spec caused the queries itself, e.g. by looping to build an expectation.
  def entry_for(notification)
    frame = notification[:call_stack].map(&:to_s).grep(APP_FRAME).first
    return unless frame

    {
      "location" => frame.sub(/:\d+.*\z/, ""),
      "fingerprint" => notification[:fingerprint].to_s,
      "query" => notification[:queries].first
    }
  end

  def key(entry)
    entry.values_at("location", "fingerprint")
  end

  def load(path = PATH)
    File.exist?(path) ? YAML.safe_load_file(path) || [] : []
  end

  def write(entries, path = PATH)
    FileUtils.mkdir_p(File.dirname(path))
    sorted = entries.uniq { |entry| key(entry) }.sort_by { |entry| key(entry) }
    File.write(path, HEADER + sorted.to_yaml(line_width: -1).delete_prefix("---\n"))
  end

  # Entries of +todo+ that are not in +others+
  def difference(todo, others)
    keys = others.to_h { |entry| [key(entry), true] }
    todo.reject { |entry| keys.key?(key(entry)) }
  end
end
