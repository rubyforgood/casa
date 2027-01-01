# frozen_string_literal: true

require "rails_helper"

RSpec.describe Form::MultipleSelectComponent, type: :component do
  let(:form) { ActionView::Helpers::FormBuilder.new("case_contact", CaseContact.new, vc_test_view_context, {}) }
  let(:options) do
    [
      {value: 1, text: "Teacher", group: "School", subtext: "Last logged 2 days ago"},
      {value: 2, text: "Parent", group: "Family", subtext: ""},
      {value: 3, text: "Sibling", group: "Family", subtext: ""}
    ]
  end

  it "passes all contact types and only the selected IDs to the controller" do
    render_inline(described_class.new(form:, name: :contact_type_ids, options:, selected_items: [1, 3]))

    wrapper = page.find("[data-controller='multiple-select']")
    expect(wrapper["data-multiple-select-with-options-value"]).to eq("true")
    expect(JSON.parse(wrapper["data-multiple-select-options-value"], symbolize_names: true)).to eq(options)
    expect(JSON.parse(wrapper["data-multiple-select-selected-items-value"])).to eq([1, 3])
  end

  it "provides the placeholder term and labels the empty multiple select" do
    render_inline(described_class.new(
      form:, name: :contact_type_ids, options:, selected_items: [], placeholder_term: "contact types"
    ))

    wrapper = page.find("[data-controller='multiple-select']")
    expect(wrapper["data-multiple-select-placeholder-term-value"]).to eq("contact types")
    expect(JSON.parse(wrapper["data-multiple-select-selected-items-value"])).to eq([])
    expect(wrapper).to have_css("select[multiple][name='case_contact[contact_type_ids][]'][aria-label='Contact types']")
  end

  it "falls back to the field name for the accessible label without a placeholder" do
    render_inline(described_class.new(form:, name: :draft_case_ids, options: [], selected_items: []))

    expect(page).to have_css("select[data-multiple-select-target='select'][aria-label='Draft case ids']")
  end

  # Capybara removes template contents, so inspect the fragment returned by render_inline.
  it "renders just the option label and omits the select-all templates by default" do
    fragment = render_inline(described_class.new(form:, name: :contact_type_ids, options:, selected_items: []))

    expect(fragment.at_css("template[data-multiple-select-target='option']").text.strip).to eq("DATA_LABEL")
    expect(page).to have_css("[data-controller='multiple-select'][data-multiple-select-show-all-option-value='false']")
    expect(fragment.at_css("template[data-multiple-select-target='selectAllOption']")).to be_nil
    expect(fragment.at_css("template[data-multiple-select-target='hiddenItem']")).to be_nil
  end

  it "adds subtext to options but keeps only the label on selected items" do
    fragment = render_inline(described_class.new(
      form:, name: :contact_type_ids, options:, selected_items: [], render_option_subtext: true
    ))

    option = fragment.at_css("template[data-multiple-select-target='option']")
    expect(option.text).to include("DATA_LABEL", "DATA_SUB_TEXT")
    expect(fragment.at_css("template[data-multiple-select-target='item']").text.strip).to eq("DATA_LABEL")
  end

  it "provides the select-all option and its hidden item when enabled" do
    fragment = render_inline(described_class.new(
      form:, name: :contact_type_ids, options:, selected_items: [], show_all_option: true
    ))

    expect(page).to have_css("[data-multiple-select-show-all-option-value='true']")
    expect(fragment.at_css("template[data-multiple-select-target='selectAllOption']").text.strip).to eq("DATA_LABEL")
    expect(fragment.at_css("template[data-multiple-select-target='hiddenItem'] .d-none")).to be_present
  end
end
