class Users::TokensController < ApplicationController
  rate_limit to: 30, within: 1.minute, only: :refresh,
    store: RATE_LIMIT_STORE, with: -> { render_rate_limited }

  def refresh
    user = SessionIssuer.rotate!(raw: cookies[SessionIssuer::COOKIE], request: request, cookies: cookies)
    unless user.is_a?(User)
      render json: {error: "Please log in to continue."}, status: :unauthorized
      return
    end

    SessionIssuer.dispatch_access_token!(user, response)
    render json: {
      message: "Signed in successfully",
      user: SessionIssuer.user_json(user)
    }, status: :ok
  end
end
