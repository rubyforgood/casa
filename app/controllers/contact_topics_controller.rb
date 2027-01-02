class ContactTopicsController < ApplicationController
  layout "casa_app"
  before_action -> { @active_nav = "settings" }
  before_action :set_contact_topic, only: %i[edit update soft_delete]
  after_action :verify_authorized

  # GET /contact_topics/new
  def new
    @contact_topic = ContactTopic.new(casa_org_id: current_user.casa_org_id)
    authorize @contact_topic
  end

  # GET /contact_topics/1/edit
  def edit
    authorize @contact_topic
  end

  # POST /contact_topics or /contact_topics.json
  def create
    @contact_topic = ContactTopic.new(contact_topic_params.merge(casa_org_id: current_user.casa_org_id))
    authorize @contact_topic

    if @contact_topic.save
      redirect_to edit_casa_org_path(current_organization), notice: "Contact topic was successfully created."
    else
      render :new, status: :unprocessable_content
    end
  end

  # PATCH/PUT /contact_topics/1 or /contact_topics/1.json
  def update
    authorize @contact_topic

    if @contact_topic.update(contact_topic_params)
      redirect_to edit_casa_org_path(current_organization), notice: "Contact topic was successfully updated."
    else
      render :edit, status: :unprocessable_content
    end
  end

  # DELETE /contact_topics/1/soft_delete
  def soft_delete
    authorize @contact_topic

    if @contact_topic.update(soft_delete: true)
      redirect_to edit_casa_org_path(current_organization), notice: "Contact topic was successfully removed."
    else
      render :show, status: :unprocessable_content
    end
  end

  private

  # Use callbacks to share common setup or constraints between actions.
  def set_contact_topic
    @contact_topic = current_organization.contact_topics.find(params[:id])
  end

  # Only allow a list of trusted parameters through. The org is never taken from params: new topics
  # belong to the creator's org and existing topics cannot be moved to another one.
  def contact_topic_params
    params.require(:contact_topic).permit(:question, :details, :active, :exclude_from_court_report)
  end
end
