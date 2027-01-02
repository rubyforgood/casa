class CaseCourtOrderPolicy < ApplicationPolicy
  def destroy?
    CasaCasePolicy.new(user, record.casa_case).update_court_orders?
  end
end
