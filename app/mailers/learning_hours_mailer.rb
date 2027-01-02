class LearningHoursMailer < ApplicationMailer
  def learning_hours_report_email(user)
    # user is either an Admin or Supervisor, this mailer is invoked through the rake task :monthly_learning_hours_report.rake
    @user = user
    @casa_org = @user.casa_org

    # Sent on the 1st, so report on the month that just ended
    @month = Time.current.prev_month
    learning_hours = LearningHour.where(user: @casa_org.users, occurred_at: @month.all_month)
      .includes(:user, :learning_hour_type)
    csv_data = LearningHoursExportCsvService.new(learning_hours).perform

    attachments["learning-hours-report-#{@month.strftime("%Y-%m")}.csv"] = csv_data

    mail(to: @user.email, subject: "Learning Hours Report for #{@month.strftime("%B, %Y")}.")
  end
end
