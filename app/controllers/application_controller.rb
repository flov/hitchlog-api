class ApplicationController < ActionController::API
  include ActionController::Cookies

  before_action :configure_permitted_parameters, if: :devise_controller?

  protected

  # Used as `with:` by every `rate_limit` in the app.
  def render_rate_limited
    render json: {error: "Too many requests. Please try again later."}, status: :too_many_requests
  end

  def configure_permitted_parameters
    devise_parameter_sanitizer.permit(:sign_up, keys: [:date_of_birth, :gender, :username])
  end
end
