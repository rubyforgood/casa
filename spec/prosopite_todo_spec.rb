require "rails_helper"

RSpec.describe ProsopiteTodo do
  def notification(*frames)
    {call_stack: frames, fingerprint: "abc", queries: ["SELECT 1", "SELECT 2"]}
  end

  def entry(location, fingerprint = "abc")
    {"location" => location, "fingerprint" => fingerprint, "query" => "SELECT 1"}
  end

  describe ".entry_for" do
    it "uses the first application frame, without its line number" do
      result = described_class.entry_for(notification("config/x.rb:1", "app/models/user.rb:84:in 'name'", "app/b.rb:2"))

      expect(result).to eq(entry("app/models/user.rb"))
    end

    it "is nil when only the spec is in the call stack" do
      expect(described_class.entry_for(notification("spec/models/user_spec.rb:3"))).to be_nil
    end
  end

  describe ".difference" do
    it "matches on location and fingerprint, ignoring the sample query" do
      todo = [entry("app/a.rb"), entry("app/a.rb", "def"), entry("app/b.rb")]
      others = [entry("app/a.rb").merge("query" => "SELECT 3")]

      expect(described_class.difference(todo, others)).to eq([entry("app/a.rb", "def"), entry("app/b.rb")])
    end
  end
end
