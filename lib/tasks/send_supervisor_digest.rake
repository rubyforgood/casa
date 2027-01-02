desc "Send an email to supervisors each week to share an overview of their volunteers' activities"
task send_supervisor_digest: :wait_for_database do
  SupervisorWeeklyDigest.new.send!
end
