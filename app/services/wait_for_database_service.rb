# frozen_string_literal: true

# Connects to the database before a scheduled rake task does any work, retrying with a
# backoff so a brief outage does not cost the whole run (issue #7609).
#
# Only the connection is retried, never the task: re-running a task that failed partway through
# could send duplicate notifications, emails or texts. If the database stays down the last error
# is raised, so the task still fails and is reported.
class WaitForDatabaseService
  # Seconds to wait before each retry, almost 4 minutes in all: a restart or failover can refuse
  # connections for a while, and a scheduled job can afford to wait.
  BACKOFF = [5, 15, 30, 60, 120].freeze

  # ConnectionFailed is a connection dropped while it was being set up, as in a failover.
  CONNECTION_ERRORS = [ActiveRecord::ConnectionNotEstablished, ActiveRecord::ConnectionFailed].freeze

  def initialize(backoff: BACKOFF)
    @backoff = backoff
  end

  def perform
    delays = backoff.dup

    begin
      ActiveRecord::Base.lease_connection.verify!
    rescue *CONNECTION_ERRORS => error
      delay = delays.shift
      raise if delay.nil?

      Rails.logger.warn("Database unreachable, retrying in #{delay}s: #{error.message}")
      sleep(delay)
      retry
    end
  end

  private

  attr_reader :backoff
end
