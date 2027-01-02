require "rails_helper"

RSpec.describe WaitForDatabaseService do
  subject(:service) { described_class.new(backoff: [2, 5]) }

  let(:connection) { ActiveRecord::Base.lease_connection }
  let(:error) { ActiveRecord::ConnectionNotEstablished.new("timeout expired") }

  before { allow(service).to receive(:sleep) }

  describe "#perform" do
    it "does not wait when the database is reachable" do
      service.perform

      expect(service).not_to have_received(:sleep)
    end

    it "succeeds after a transient failure" do
      attempts = 0
      allow(connection).to receive(:verify!) do
        attempts += 1
        raise error if attempts == 1
      end

      expect { service.perform }.not_to raise_error
      expect(attempts).to eq(2)
      expect(service).to have_received(:sleep).once.with(2)
    end

    it "retries a connection dropped while it was being set up" do
      allow(connection).to receive(:verify!).and_invoke(
        -> { raise ActiveRecord::ConnectionFailed, "server closed the connection unexpectedly" },
        -> {}
      )

      expect { service.perform }.not_to raise_error
      expect(connection).to have_received(:verify!).twice
    end

    it "retries by default" do
      service = described_class.new
      allow(service).to receive(:sleep)
      allow(connection).to receive(:verify!).and_raise(error)

      expect { service.perform }.to raise_error(error)
      expect(service).to have_received(:sleep).exactly(described_class::BACKOFF.size).times
    end

    it "raises after the last attempt, backing off between attempts" do
      delays = []
      allow(service).to receive(:sleep) { |delay| delays << delay }
      allow(connection).to receive(:verify!).and_raise(error)

      expect { service.perform }.to raise_error(error)
      expect(connection).to have_received(:verify!).exactly(3).times
      expect(delays).to eq([2, 5])
    end

    it "does not retry other errors" do
      allow(connection).to receive(:verify!).and_raise(ActiveRecord::NoDatabaseError)

      expect { service.perform }.to raise_error(ActiveRecord::NoDatabaseError)
      expect(service).not_to have_received(:sleep)
    end
  end
end
