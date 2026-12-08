class Users::SessionsController < Devise::SessionsController
  respond_to :json

  rate_limit to: 10, within: 1.minute, only: :create,
    store: RATE_LIMIT_STORE, with: -> { render_rate_limited }
  rate_limit to: 5, within: 10.minutes, only: :create, name: "per-email",
    by: -> { params.dig(:user, :email).to_s.strip.downcase },
    store: RATE_LIMIT_STORE, with: -> { render_rate_limited }

  private

  def respond_with(_resource, _opts = {})
    SessionIssuer.issue_refresh!(user: current_user, request: request, cookies: cookies)
    render json: {
      message: "Signed in successfully",
      user: SessionIssuer.user_json(current_user)
    }, status: :ok
  end

  def respond_to_on_destroy(**)
    had_refresh = SessionIssuer.revoke_refresh_cookie!(cookies: cookies)
    log_out_success && return if current_user || had_refresh

    log_out_failure
  end

  def log_out_success
    render json: {message: "you are logged out."}, status: :ok
  end

  def log_out_failure
    render json: {error: "Hmm nothing happened"}, status: :unauthorized
  end
end
