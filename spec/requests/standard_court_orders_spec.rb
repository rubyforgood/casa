require "rails_helper"

RSpec.describe "/standard_court_orders", type: :request do
  let(:casa_org) { create(:casa_org) }
  let(:other_org) { create(:casa_org) }
  let(:admin) { create(:casa_admin, casa_org: casa_org) }
  let!(:standard_court_order) { create(:standard_court_order, casa_org: casa_org, value: "Family therapy") }
  let!(:other_org_order) { create(:standard_court_order, casa_org: other_org, value: "Other org order") }

  before { sign_in admin }

  describe "GET /new" do
    it "renders a successful response" do
      get new_standard_court_order_url
      expect(response).to be_successful
    end

    it "does not permit a supervisor" do
      sign_in create(:supervisor, casa_org: casa_org)
      get new_standard_court_order_url
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq("Sorry, you are not authorized to perform this action.")
    end

    it "does not permit a volunteer" do
      sign_in create(:volunteer, casa_org: casa_org)
      get new_standard_court_order_url
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq("Sorry, you are not authorized to perform this action.")
    end
  end

  describe "GET /edit" do
    it "renders a successful response" do
      get edit_standard_court_order_url(standard_court_order)
      expect(response).to be_successful
      expect(response.body).to include(standard_court_order.value)
    end

    it "does not let an admin edit another organization's order" do
      get edit_standard_court_order_url(other_org_order)
      expect(response).to redirect_to(root_path)
      expect(flash[:alert]).to eq("Sorry, you are not authorized to perform this action.")
    end
  end

  describe "POST /create" do
    context "with valid parameters" do
      let(:attributes) { {casa_org_id: other_org.id, value: "Supervised visits"} }

      it "creates an order in the admin's own organization" do
        expect {
          post standard_court_orders_url, params: {standard_court_order: attributes}
        }.to change(StandardCourtOrder, :count).by(1)

        created = StandardCourtOrder.last
        expect(created.casa_org).to eq(casa_org)
        expect(created.value).to eq("Supervised visits")
      end

      it "redirects to the organization settings" do
        post standard_court_orders_url, params: {standard_court_order: attributes}
        expect(response).to redirect_to(edit_casa_org_path(casa_org))
        expect(flash[:notice]).to eq("Standard court order was successfully created.")
      end
    end

    context "with invalid parameters" do
      it "does not create a blank order" do
        expect {
          post standard_court_orders_url, params: {standard_court_order: {value: ""}}
        }.not_to change(StandardCourtOrder, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end

      it "does not create a duplicate value in the same organization" do
        expect {
          post standard_court_orders_url, params: {standard_court_order: {value: standard_court_order.value.upcase}}
        }.not_to change(StandardCourtOrder, :count)
        expect(response).to have_http_status(:unprocessable_content)
      end
    end

    it "does not permit a supervisor" do
      sign_in create(:supervisor, casa_org: casa_org)
      expect {
        post standard_court_orders_url, params: {standard_court_order: {value: "Nope"}}
      }.not_to change(StandardCourtOrder, :count)
      expect(response).to redirect_to(root_path)
    end
  end

  describe "PATCH /update" do
    context "with valid parameters" do
      it "updates the value and keeps the organization" do
        patch standard_court_order_url(standard_court_order),
          params: {standard_court_order: {casa_org_id: other_org.id, value: "Updated order"}}

        expect(response).to redirect_to(edit_casa_org_path(casa_org))
        expect(flash[:notice]).to eq("Standard court order was successfully updated.")
        standard_court_order.reload
        expect(standard_court_order.value).to eq("Updated order")
        expect(standard_court_order.casa_org).to eq(casa_org)
      end
    end

    context "with invalid parameters" do
      it "does not update to a blank value" do
        patch standard_court_order_url(standard_court_order), params: {standard_court_order: {value: ""}}
        expect(response).to have_http_status(:unprocessable_content)
        expect(standard_court_order.reload.value).to eq("Family therapy")
      end
    end

    it "does not update another organization's order" do
      patch standard_court_order_url(other_org_order), params: {standard_court_order: {value: "Hijacked"}}
      expect(response).to redirect_to(root_path)
      expect(other_org_order.reload.value).to eq("Other org order")
    end
  end

  describe "DELETE /destroy" do
    it "deletes the order and redirects to the organization settings" do
      expect {
        delete standard_court_order_url(standard_court_order)
      }.to change(StandardCourtOrder, :count).by(-1)

      expect(response).to redirect_to(edit_casa_org_path(casa_org))
      expect(flash[:notice]).to eq("Standard court order was successfully deleted.")
    end

    it "does not delete another organization's order" do
      expect {
        delete standard_court_order_url(other_org_order)
      }.not_to change(StandardCourtOrder, :count)
      expect(response).to redirect_to(root_path)
    end
  end
end
