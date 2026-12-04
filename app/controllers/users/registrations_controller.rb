class Users::RegistrationsController < Devise::RegistrationsController
  respond_to :json

  rate_limit to: 5, within: 1.minute, only: :create,
    store: RATE_LIMIT_STORE, with: -> { render_rate_limited }

  def create
    super
  end

  private

  def respond_with(resource, opts = {})
    register_success && return if resource.persisted?

    register_failed
  end

  def register_success
    render json: {
      message: "Signed up successfully",
      user: current_user
    }, status: :ok
  end

  def register_failed
    render json: {
      error: resource.errors.full_messages.join(", ")
    }, status: :unprocessable_entity
  end
end
