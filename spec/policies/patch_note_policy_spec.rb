require "rails_helper"

RSpec.describe PatchNotePolicy, type: :policy do
  describe "Scope#resolve" do
    let(:deploy_time) { Time.current }
    let(:all_users) { create(:patch_note_group, :all_users) }
    let(:restricted) { create(:patch_note_group, :only_supervisors_and_admins) }

    let!(:public_note) do
      create(:patch_note, patch_note_group: all_users, created_at: deploy_time - 1.day)
    end

    let!(:restricted_note) do
      create(:patch_note, patch_note_group: restricted, created_at: deploy_time - 1.day)
    end

    let!(:future_note) do
      create(:patch_note, patch_note_group: all_users, created_at: deploy_time + 1.day)
    end

    before do
      Health.instance.update!(latest_deploy_time: deploy_time)
    end

    it "only shows permitted notes to volunteers" do
      user = create(:volunteer)

      expect(described_class::Scope.new(user, PatchNote.all).resolve)
        .to contain_exactly(public_note)
    end

    it "shows restricted notes to supervisors" do
      user = create(:supervisor)

      expect(described_class::Scope.new(user, PatchNote.all).resolve)
        .to contain_exactly(public_note, restricted_note)
    end

    it "shows restricted notes to CASA admins" do
      user = create(:casa_admin)

      expect(described_class::Scope.new(user, PatchNote.all).resolve)
        .to contain_exactly(public_note, restricted_note)
    end
  end
end
