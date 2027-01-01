module Deployment
  class CreateDefaultStandardCourtOrdersService
    DEFAULT_STANDARD_COURT_ORDERS = StandardCourtOrder::DEFAULT_STANDARD_COURT_ORDERS

    def create_defaults
      CasaOrg.find_each do |casa_org|
        DEFAULT_STANDARD_COURT_ORDERS.each do |value|
          casa_org.standard_court_orders.find_or_create_by!(value: value)
        end
      end
    end
  end
end
