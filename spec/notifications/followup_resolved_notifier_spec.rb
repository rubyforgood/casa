require "rails_helper"

RSpec.describe FollowupResolvedNotifier, type: :model do
  let(:created_by) { create(:user, display_name: "Grace Hopper") }
  let(:followup) { create(:followup, :without_note) }

  describe "title" do
    it "returns 'Followup resolved'" do
      notifier = FollowupResolvedNotifier.with(followup: followup, created_by: created_by)

      expect(notifier.title).to eq "Followup resolved"
    end
  end

  describe "message" do
    it "includes the creator's display name" do
      notifier = FollowupResolvedNotifier.with(followup: followup, created_by: created_by)

      # NOTE: unlike FollowupNotifier#build_message (which calls the public
      # `created_by` method), this calls the private `created_by_name` method
      # directly. Both resolve identically here since `created_by` just
      # delegates to `created_by_name`, but it's an inconsistency worth
      # flagging rather than fixing in a test-only PR.
      expect(notifier.message).to eq "Grace Hopper resolved a follow up. Click to see more."
    end
  end

  describe "url" do
    it "includes the case contact edit path and the notification id" do
      notifier = FollowupResolvedNotifier.with(followup: followup, created_by: created_by)
      notifier.save!

      expect(notifier.url).to eq "/case_contacts/#{followup.case_contact_id}/edit?notification_id=#{notifier.id}"
    end

    it "omits notification_id when the notifier has not been persisted" do
      # NOTE: characterizing current behavior - Rails drops nil query params,
      # so an undelivered/unsaved notifier's url has no notification_id at all.
      notifier = FollowupResolvedNotifier.with(followup: followup, created_by: created_by)

      expect(notifier.url).to eq "/case_contacts/#{followup.case_contact_id}/edit"
    end
  end

  describe "email delivery" do
    let(:volunteer) { create(:volunteer, receive_email_notifications: true) }
    let(:case_contact) { create(:case_contact, creator: volunteer) }
    let(:followup) { create(:followup, :without_note, case_contact: case_contact) }

    # Notifying enqueues one job, which then enqueues the email as a second job.
    def deliver_after
      FollowupResolvedNotifier.with(followup: followup, created_by: created_by).deliver(volunteer)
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
