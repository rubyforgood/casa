class LearningHoursMailer < ApplicationMailer
  def learning_hours_report_email(user)
    # user is either an Admin or Supervisor, this mailer is invoked through the rake task :monthly_learning_hours_report.rake
    @user = user
    @casa_org = @user.casa_org
    zone = @casa_org&.time_zone.present? ? Time.find_zone!(@casa_org.time_zone) : Time.zone

    Time.use_zone(zone) do
      org_today = Date.current
      learning_hours = LearningHour.where(user: @casa_org.users, occurred_at: Time.current.all_month)
      csv_data = LearningHoursExportCsvService.new(learning_hours).perform

      attachments["learning-hours-report-#{org_today}.csv"] = csv_data

      mail(to: @user.email, subject: "Learning Hours Report for #{org_today.strftime("%B, %Y")}.")
    end
  end
end
