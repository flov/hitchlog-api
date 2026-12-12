# Issues the short-lived access JWT and the rotating httpOnly refresh cookie.
# Password sign-in already gets its JWT from devise-jwt; this adds the cookie
# and is also used by Google sign-in and POST /users/token/refresh.
class SessionIssuer
  COOKIE = "refresh_token"
  REFRESH_TTL = 30.days

  def self.issue_refresh!(user:, request:, cookies:)
    raw = SecureRandom.urlsafe_base64(32)
    record = RefreshToken.create!(
      user: user,
      token_digest: RefreshToken.digest(raw),
      expires_at: REFRESH_TTL.from_now,
      user_agent: request.user_agent.to_s.byteslice(0, 255),
      ip: request.remote_ip.to_s.byteslice(0, 45)
    )
    write_cookie(cookies, raw, record.expires_at)
    record
  end

  # Returns the user when the cookie was rotated, or a symbol:
  # :invalid, :expired, :reused.
  # A revoked cookie presented again revokes every refresh token for that user.
  def self.rotate!(raw:, request:, cookies:)
    if raw.blank?
      clear_cookie(cookies)
      return :invalid
    end

    issued = nil
    outcome = :invalid

    RefreshToken.transaction do
      token = RefreshToken.lock.find_by(token_digest: RefreshToken.digest(raw))
      if token.nil?
        outcome = :invalid
        next
      end

      if token.revoked_at.present?
        RefreshToken.where(user_id: token.user_id, revoked_at: nil)
          .update_all(revoked_at: Time.current, updated_at: Time.current)
        outcome = :reused
        next
      end

      if token.expires_at <= Time.current
        outcome = :expired
        next
      end

      new_raw = SecureRandom.urlsafe_base64(32)
      new_token = RefreshToken.create!(
        user: token.user,
        token_digest: RefreshToken.digest(new_raw),
        expires_at: REFRESH_TTL.from_now,
        user_agent: request.user_agent.to_s.byteslice(0, 255),
        ip: request.remote_ip.to_s.byteslice(0, 45)
      )
      token.update!(revoked_at: Time.current, replaced_by: new_token)
      issued = {raw: new_raw, expires_at: new_token.expires_at, user: token.user}
      outcome = :ok
    end

    if outcome == :ok
      write_cookie(cookies, issued[:raw], issued[:expires_at])
      return issued[:user]
    end

    clear_cookie(cookies)
    outcome
  end

  # Revokes the refresh token in the cookie, if any, and clears it.
  # Returns true when a token row existed.
  def self.revoke_refresh_cookie!(cookies:)
    raw = cookies[COOKIE]
    return false if raw.blank?

    token = RefreshToken.find_by(token_digest: RefreshToken.digest(raw))
    token.update!(revoked_at: Time.current) if token&.revoked_at.nil?
    clear_cookie(cookies)
    token.present?
  end

  def self.dispatch_access_token!(user, response)
    scope = Devise::Mapping.find_scope!(user)
    token, payload = Warden::JWTAuth::UserEncoder.new.call(user, scope, nil)
    user.on_jwt_dispatch(token, payload) if user.respond_to?(:on_jwt_dispatch)
    response.set_header("Authorization", "Bearer #{token}")
    token
  end

  def self.user_json(user)
    {
      id: user.id,
      email: user.email,
      username: user.username,
      md5_email: user.md5_email,
      avatar_url: user.display_avatar_url
    }
  end

  def self.write_cookie(cookies, raw, expires_at)
    cookies[COOKIE] = {
      value: raw,
      httponly: true,
      secure: Rails.env.production?,
      same_site: :lax,
      path: "/users",
      expires: expires_at
    }
  end

  def self.clear_cookie(cookies)
    cookies.delete(COOKIE, path: "/users")
  end
end
