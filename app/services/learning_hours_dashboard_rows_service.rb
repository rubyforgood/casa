class LearningHoursDashboardRowsService
  CACHE_TTL = 5.minutes
  Row = Data.define(:user_id, :display_name, :total_time_spent)

  # `range` (a Date range or nil) bounds the per-volunteer totals on the supervisor/admin roster.
  # nil means all time. A volunteer's own list is not aggregated, so the range does not apply there.
  def initialize(user, learning_hours_scope, range = nil)
    @user = user
    @learning_hours_scope = learning_hours_scope
    @range = range
  end

  def perform
    case @user
    when Volunteer
      @learning_hours_scope
    when Supervisor
      # Keyed by org, role, supervisor ID, and period so pagination/search clicks reuse the
      # aggregate without sharing rosters across supervisors or orgs.
      Rails.cache.fetch(cache_key("supervisor", @user.id), expires_in: CACHE_TTL) do
        supervisor_rows
      end
    when CasaAdmin
      Rails.cache.fetch(cache_key("casa_admin"), expires_in: CACHE_TTL) do
        admin_rows
      end
    else
      raise "unrecognized role #{@user.type}"
    end
  end

  private

  def admin_rows
    LearningHour
      .all_volunteers_learning_hours(@user.casa_org_id, @range)
      .map { |row| Row.new(user_id: row.user_id, display_name: row.display_name, total_time_spent: row.total_time_spent.to_i) }
  end

  def supervisor_rows
    totals_by_user_id =
      LearningHour
        .supervisor_volunteers_learning_hours(@user.id, @range)
        .index_by(&:user_id)

    assigned_volunteers.map do |id, display_name|
      Row.new(
        user_id: id,
        display_name: display_name,
        total_time_spent: totals_by_user_id[id]&.total_time_spent.to_i
      )
    end
  end

  def assigned_volunteers
    Volunteer
      .joins(:supervisor_volunteer)
      .where(casa_org_id: @user.casa_org_id, supervisor_volunteers: {supervisor_id: @user.id})
      .order(:display_name)
      .pluck(:id, :display_name)
  end

  def cache_key(*role_parts)
    ["learning_hours_roster", "v1", "org", @user.casa_org_id, *role_parts, period_cache_key]
  end

  def period_cache_key
    return "all" unless @range

    separator = @range.exclude_end? ? "..." : ".."
    "#{serialize_bound(@range.begin)}#{separator}#{serialize_bound(@range.end)}"
  end

  def serialize_bound(value)
    case value
    when DateTime, Time, ActiveSupport::TimeWithZone
      value.utc.iso8601(6)
    when Date
      value.iso8601
    else
      value.to_s
    end
  end
end
