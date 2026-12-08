class Users::GoogleAuthController < ApplicationController
  rate_limit to: 10, within: 1.minute, only: [:create, :complete],
    store: RATE_LIMIT_STORE, with: -> { render_rate_limited }

  def create
    result = GoogleAccounts.resolve(params[:credential])
    if result.is_a?(User)
      sign_in_user(result)
    else
      render json: result, status: :ok
    end
  rescue GoogleAccounts::Error => e
    render json: {error: e.message}, status: e.status
  end

  def complete
    user = GoogleAccounts.complete(params[:signup_token], user_params)
    sign_in_user(user)
  rescue GoogleAccounts::Error => e
    render json: {error: e.message}, status: e.status
  end

  private

  def sign_in_user(user)
    SessionIssuer.issue_refresh!(user: user, request: request, cookies: cookies)
    SessionIssuer.dispatch_access_token!(user, response)
    render json: {
      message: "Signed in successfully",
      user: SessionIssuer.user_json(user)
    }, status: :ok
  end

  def user_params
    source = params[:user]
    source = ActionController::Parameters.new unless source.respond_to?(:permit)
    source.permit(:username, :gender, :date_of_birth)
  end
end
