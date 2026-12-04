class MailsController < ApplicationController
  rate_limit to: 3, within: 1.minute, only: :contact_form,
    store: RATE_LIMIT_STORE, with: -> { render_rate_limited }

  # POST /users/contact_form
  def contact_form
    if UserMailer.contact_form(
      contact_form_params[:message],
      contact_form_params[:name],
      contact_form_params[:email]
    ).deliver_now
      render json: {message: "sent"}
    else
      render json: {error: "message not sent"}, status: :unprocessable_entity
    end
  end

  private

  def contact_form_params
    params.fetch(:contact_form, {}).permit(:email, :message, :name)
  end
end
