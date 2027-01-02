# frozen_string_literal: true

require "rails_helper"

RSpec.describe Form::MultipleSelect::ItemComponent, type: :component do
  it "renders a pill badge with the escaped item text placeholder" do
    render_inline(described_class.new)

    expect(page).to have_css("div.badge.rounded-pill", text: "${escape(data.text)}")
  end
end
