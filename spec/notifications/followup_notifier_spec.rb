require "rails_helper"

RSpec.describe FollowupNotifier, type: :model do
  let(:created_by) { create(:user, display_name: "Ada Lovelace") }

  describe "title" do
    it "returns 'New followup'" do
      followup = create(:followup, :without_note)

      notifier = FollowupNotifier.with(followup: followup, created_by: created_by)

      expect(notifier.title).to eq "New followup"
    end
  end

  describe "url" do
    it "returns the edit path for the followup's case contact" do
      followup = create(:followup, :without_note)

      notifier = FollowupNotifier.with(followup: followup, created_by: created_by)

      expect(notifier.url).to eq "/case_contacts/#{followup.case_contact_id}/edit"
    end

    it "falls back to the case contacts list when the followup no longer exists" do
      notifier = FollowupNotifier.with(followup: nil, created_by: created_by)

      expect(notifier.url).to eq "/case_contacts"
    end
  end

  describe "message" do
    context "when the followup has a note" do
      it "joins the message with newlines and includes the note" do
        followup = create(:followup, :with_note, note: "Needs signature")

        notifier = FollowupNotifier.with(followup: followup, created_by: created_by)

        expect(notifier.message).to eq(
          "Ada Lovelace has flagged a Case Contact that needs follow up.\n" \
          "Note: Needs signature\n" \
          "Click to see more."
        )
      end
    end

    context "when the followup has no note" do
      it "joins the message with spaces and omits the note" do
        followup = create(:followup, :without_note)

        notifier = FollowupNotifier.with(followup: followup, created_by: created_by)

        expect(notifier.message).to eq(
          "Ada Lovelace has flagged a Case Contact that needs follow up. Click to see more."
        )
      end
    end

    context "when the followup no longer exists" do
      it "omits the note instead of raising" do
        notifier = FollowupNotifier.with(followup: nil, created_by: created_by)

        expect(notifier.message).to eq(
          "Ada Lovelace has flagged a Case Contact that needs follow up. Click to see more."
        )
      end
    end
  end

  describe "renderable?" do
    it "is true when the followup still exists" do
      followup = create(:followup, :without_note)

      notifier = FollowupNotifier.with(followup: followup, created_by: created_by)

      expect(notifier).to be_renderable
    end

    it "is false when the followup is gone" do
      notifier = FollowupNotifier.with(followup: nil, created_by: created_by)

      expect(notifier).not_to be_renderable
    end
  end

  describe "email delivery" do
    let(:volunteer) { create(:volunteer, receive_email_notifications: true) }
    let(:case_contact) { create(:case_contact, creator: volunteer) }
    let(:followup) { create(:followup, :without_note, case_contact: case_contact) }

    # Notifying enqueues one job, which then enqueues the email as a second job.
    def deliver_after
      FollowupNotifier.with(followup: followup, created_by: created_by).deliver(volunteer)
      perform_enqueued_jobs
      yield
      perform_enqueued_jobs
    end

    it "emails the recipient" do
      deliver_after {}

      expect(ActionMailer::Base.deliveries.map(&:to)).to eq([[volunteer.email]])
    end

    it "sends nothing when the case contact is deleted before the job runs" do
      deliver_after { case_contact.destroy }

      expect(ActionMailer::Base.deliveries).to be_empty
    end

    it "sends nothing when the draft is discarded before the job runs" do
      deliver_after { case_contact.discard! }

      expect(ActionMailer::Base.deliveries).to be_empty
    end
  end
end
