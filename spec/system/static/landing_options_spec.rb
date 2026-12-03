require "rails_helper"
require "axe-rspec"

# Candidate landing pages under design review (StaticController#landing_preview). Each option must
# keep everything the live landing page's specs rely on (spec/system/static/index_spec.rb and
# spec/system/sessions/new_spec.rb), so whichever one is chosen can replace static#index as is.
RSpec.describe "landing page options", type: :system do
  StaticController::LANDING_OPTIONS.each_key do |option|
    context "option #{option}", :js do
      before do
        create_list(:casa_org, 2, :with_logo, display_name: "CASA of Awesome")
        create(:casa_org) # no logo, so it must not be listed
        visit landing_preview_path(option: option)
      end

      it "keeps the log in entry point and the contact email" do
        expect(page).to have_link("Log in", href: new_user_session_path)
        expect(page).to have_text(/Want to use (CASA Hub|the CASA volunteer tracking app)\?/)
        expect(page).to have_css("a[href='mailto:casa@rubyforgood.org?Subject=CASA%20Interest']")
      end

      it "lists only the organizations that have logos" do
        # Some options reveal sections as they scroll into view, so scroll here before reading it.
        scroll_to(find("#organizations", visible: :all), align: :center)
        expect(page).to have_text "CASA organizations powered by our app"
        within("#organizations") do
          expect(page).to have_css(".org_logo", count: 2)
          expect(page).to have_text "CASA of Awesome"
        end
      end

      it "has one h1 and a main landmark for the skip link" do
        expect(page).to have_css("h1", count: 1)
        expect(page).to have_css("main#main")
      end

      it "is axe clean at desktop and mobile widths" do
        expect(page).to be_axe_clean
        page.driver.browser.manage.window.resize_to(390, 900)
        visit landing_preview_path(option: option)
        expect(page).to be_axe_clean
      ensure
        page.driver.browser.manage.window.resize_to(1280, 1900)
      end
    end
  end
end
