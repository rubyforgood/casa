class NotesController < ApplicationController
  layout "casa_app"

  before_action -> { @active_nav = "volunteers" }, only: %i[edit update]
  before_action :find_volunteer
  before_action :find_note, only: %i[edit update destroy]

  def create
    authorize Note
    @note = @volunteer.notes.new(note_params)

    if @note.save
      redirect_to edit_volunteer_path(@volunteer)
    else
      redirect_to edit_volunteer_path(@volunteer), alert: @note.errors.full_messages.to_sentence
    end
  end

  def edit
    authorize @note
  end

  def update
    authorize @note

    if @note.update(note_params)
      redirect_to edit_volunteer_path(@volunteer)
    else
      render :edit, status: :unprocessable_content
    end
  end

  def destroy
    authorize @note
    @note.destroy

    redirect_to edit_volunteer_path(@volunteer)
  end

  private

  def find_note
    @note = @volunteer.notes.find_by(id: params[:id])
    redirect_to root_path unless @note
  end

  def find_volunteer
    @volunteer = current_user.casa_org.volunteers.find_by(id: params[:volunteer_id])
    redirect_to root_path unless @volunteer
  end

  def note_params
    params.require(:note).permit(:content).merge({creator_id: current_user.id})
  end
end
