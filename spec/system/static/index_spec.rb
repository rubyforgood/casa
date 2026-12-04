require "rails_helper"
require "axe-rspec"

RSpec.describe "static/index", type: :system do
  context "when visiting the CASA landing page", :js do
    describe "when all organizations have logos" do
      before do
        create_list(:casa_org, 3, :with_logo, display_name: "CASA of Awesome")
        visit root_path
      end

      it "has CASA organizations section" do
        scroll_to(find("#organizations", visible: :all), align: :center)
        expect(page).to have_text "CASA organizations powered by our app"
        expect(page).to have_text "CASA of Awesome"
      end

      it "displays all organizations that have attached logos" do
        within("#organizations") do
          expect(page).to have_css(".org_logo", count: 3)
        end
      end
    end

    describe "when some orgs are missing logos" do
      before do
        create(:casa_org, :with_logo)
        create(:casa_org)
        visit root_path
      end

      it "does not display organizations that don't have attached logos" do
        within("#organizations") do
          expect(page).to have_css(".org_logo", count: 1)
        end
      end
    end

    describe "the page itself" do
      before { visit root_path }

      it "keeps the log in entry point and the contact email" do
        expect(page).to have_link("Log in", href: new_user_session_path)
        expect(page).to have_text "Want to use CASA Hub?"
        expect(page).to have_css("a[href^='mailto:casa@rubyforgood.org']")
      end

      it "has one h1 and a main landmark for the skip link" do
        expect(page).to have_css("h1", count: 1)
        expect(page).to have_css("main#main")
      end

      it "is axe clean at desktop and mobile widths" do
        expect(page).to be_axe_clean
        page.driver.browser.manage.window.resize_to(390, 900)
        visit root_path
        expect(page).to be_axe_clean
      ensure
        page.driver.browser.manage.window.resize_to(1280, 1900)
      end
    end

    describe "the get started dialog" do
      before { visit root_path }

      it "opens in place from the hero, says what to send and closes with Escape" do
        within("main") { click_link "Get started", match: :first }
        expect(page).to have_css("dialog[open]")
        within("dialog") do
          expect(page).to have_text "Get started with CASA Hub"
          expect(page).to have_text "The name and email of your first admin"
          expect(page).to have_link("Open in my email app", href: /\Amailto:casa@rubyforgood\.org\?subject=CASA%20Hub%20for%20%5Byour%20program%5D&body=.*first%20admin/i)
        end
        expect(page).to have_current_path(root_path)
        page.driver.browser.action.send_keys(:escape).perform
        expect(page).to have_no_css("dialog[open]")
      end

      it "is axe clean while open" do
        within("main") { click_link "Get started", match: :first }
        expect(page).to have_css("dialog[open]")
        expect(page).to be_axe_clean
      end
    end
  end

  context "when a user is signed in" do
    it "redirects away from the landing page" do
      sign_in create(:volunteer)
      visit root_path
      expect(page).not_to have_text "A year of showing up"
    end
  end
end
