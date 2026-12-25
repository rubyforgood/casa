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
          expect(page).to have_css("li:has(.org_logo)", text: "CASA of Awesome", count: 3)
        end
      end
    end

    describe "when some orgs are missing logos" do
      before do
        create(:casa_org, :with_logo, display_name: "CASA with a logo")
        create(:casa_org, display_name: "CASA without a logo")
        visit root_path
      end

      it "does not display organizations that don't have attached logos" do
        within("#organizations") do
          expect(find("li", text: "CASA with a logo")).to have_css(".org_logo")
          expect(page).to have_no_text "CASA without a logo"
        end
      end
    end

    describe "the organization cards" do
      it "uses each organization's uploaded logo and hides the two example cards" do
        create(:casa_org, :with_logo, name: "CASA Organization #1", display_name: "CASA Organization #1")
        create(:casa_org, :with_logo, name: "CASA Organization #2", display_name: "CASA Organization #2")
        prince_george = create(:casa_org, :with_logo, display_name: "Prince George CASA")
        anne_arundel = create(:casa_org, :with_logo, display_name: "Anne Arundel County CASA")
        visit root_path

        within("#organizations") do
          [prince_george, anne_arundel].each do |org|
            expect(find("li", text: org.display_name)).to have_css("img.org_logo[src$='#{rails_blob_path(org.logo, only_path: true)}']")
          end
          expect(page).to have_no_css("img.org_logo[src='/logo.jpeg']")
          expect(page).to have_no_text "Voices for Children Montgomery"
          expect(page).to have_no_text "Southeast Nebraska CASA"
          expect(page).to have_no_text "CASA Organization #1"
          expect(page).to have_no_text "CASA Organization #2"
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

    describe "the copy buttons" do
      let(:email) { "casa@rubyforgood.org" }

      def clipboard_text
        page.evaluate_async_script(<<~JS)
          const done = arguments[arguments.length - 1]
          navigator.clipboard.readText().then(done, (error) => done("READ ERROR: " + error))
        JS
      end

      before do
        page.driver.browser.execute_cdp("Browser.grantPermissions", permissions: %w[clipboardReadWrite clipboardSanitizedWrite])
      end

      it "copies the email from the contact band" do
        visit root_path
        click_button "Copy email"
        expect(page).to have_button("Copied")
        expect(clipboard_text).to eq email
      end

      it "copies the email and the template from the dialog" do
        visit root_path
        within("main") { click_link "Get started", match: :first }
        within("dialog[open]") do
          click_button "Copy", exact: true
          expect(page).to have_button("Copied")
        end
        expect(clipboard_text).to eq email

        within("dialog[open]") { click_button "Copy the email template" }
        expect(page).to have_css("dialog[open] [role='status']", text: "Email template copied", visible: :all)
        expect(clipboard_text).to start_with "Subject: CASA Hub for [your program]"
      end

      # A phone opening a dev server by its network address is not a secure context, so
      # navigator.clipboard is missing. The buttons must still appear and work instead of leaving the
      # email in a box that looks like a disabled field.
      context "without the Clipboard API (plain http)" do
        before do
          source = <<~JS
            Object.defineProperty(window, "isSecureContext", {value: false, configurable: true})
            Object.defineProperty(navigator, "clipboard", {value: undefined, configurable: true})
          JS
          @insecure_script_id = page.driver.browser.execute_cdp("Page.addScriptToEvaluateOnNewDocument", source: source)["identifier"]
        end

        after do
          page.driver.browser.execute_cdp("Page.removeScriptToEvaluateOnNewDocument", identifier: @insecure_script_id) if @insecure_script_id
        end

        def restore_clipboard_api
          page.execute_script("delete navigator.clipboard")
        end

        it "still shows and uses Copy email in the contact band" do
          visit root_path
          expect(page.evaluate_script("navigator.clipboard")).to be_nil
          click_button "Copy email"
          expect(page).to have_button("Copied")
          restore_clipboard_api
          expect(clipboard_text).to eq email
        end

        it "still shows and uses both copy buttons in the dialog" do
          visit root_path
          within("main") { click_link "Get started", match: :first }
          within("dialog[open]") do
            click_button "Copy", exact: true
            expect(page).to have_button("Copied")
          end
          restore_clipboard_api
          expect(clipboard_text).to eq email

          within("dialog[open]") { click_button "Copy the email template" }
          expect(page).to have_css("dialog[open] [role='status']", text: "Email template copied", visible: :all)
          restore_clipboard_api
          expect(clipboard_text).to start_with "Subject: CASA Hub for [your program]"
        end
      end
    end

    describe "the Storybook dialog" do
      it "opens the design story from the footer and restores focus on Escape" do
        visit root_path
        within("footer") { click_button "About our design" }

        within("dialog[open]") do
          expect(page).to have_css("h2", text: "The Storybook")
          expect(page).to have_text "Once upon a time, a volunteer said hello"
          expect(page).to have_css("h3", text: "Why the bottom of the page looks like night")
        end

        page.driver.browser.action.send_keys(:escape).perform
        expect(page).to have_no_css("dialog[open]")
        expect(page).to have_css("footer button:focus", text: "About our design")
        expect(page).to have_current_path(root_path)
      end

      it "keeps the close control available while reading on a phone" do
        page.driver.browser.manage.window.resize_to(390, 680)
        visit root_path
        within("footer") { click_button "About our design" }

        dialog = find("dialog[open]")
        body = dialog.find("[role='region']")
        close_button = dialog.find("button[aria-label='Close']")
        close_top = page.evaluate_script("arguments[0].getBoundingClientRect().top", close_button)
        body.scroll_to(:bottom)

        expect(page.evaluate_script("arguments[0].scrollTop", body)).to be_positive
        expect(page.evaluate_script("arguments[0].getBoundingClientRect().top", close_button)).to be_within(1).of(close_top)
        expect(page).to be_axe_clean
        close_button.click
        expect(page).to have_no_css("dialog[open]")

        within("footer") { click_button "About our design" }
        expect(page.evaluate_script("arguments[0].scrollTop", find("dialog[open] [role='region']"))).to eq(0)
      ensure
        page.driver.browser.manage.window.resize_to(1280, 1900)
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
