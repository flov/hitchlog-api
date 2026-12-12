# Verifies a Google ID token and finds, links, or prepares a Hitchlog user.
# New users are not created until they pick a username (see .complete).
class GoogleAccounts
  PROVIDER = "google"
  SIGNUP_TTL = 15.minutes

  class Error < StandardError
    attr_reader :status

    def initialize(message, status = :unauthorized)
      super(message)
      @status = status
    end
  end

  def self.resolve(credential)
    payload = verify(credential)
    sub = payload[:sub].to_s
    raise Error, "Google sign-in failed. Please try again." if sub.blank?

    picture = picture_url(payload[:picture])

    authentication = Authentication.find_by(provider: PROVIDER, uid: sub)
    if authentication
      confirm!(authentication.user)
      store_picture!(authentication.user, picture)
      return authentication.user
    end

    email = payload[:email].to_s.strip.downcase
    raise Error, "Google did not share an email address." if email.blank?

    unless verified_email?(payload)
      raise Error, "Google did not confirm this email address."
    end

    user = User.where("LOWER(email) = ?", email).first
    if user
      Authentication.create!(user: user, provider: PROVIDER, uid: sub)
      confirm!(user)
      store_picture!(user, picture)
      return user
    end

    {
      needs_username: true,
      signup_token: signup_token(sub, email, payload[:name].to_s, picture),
      suggested_username: suggest_username(payload[:name], email),
      email: email,
      name: payload[:name].presence
    }
  end

  def self.complete(signup_token, attrs)
    data = verify_signup_token(signup_token)
    raise Error, "This Google sign-in expired. Please try again." if data.nil?

    sub = data["sub"].to_s
    email = data["email"].to_s
    raise Error, "This Google sign-in expired. Please try again." if sub.blank? || email.blank?

    user = nil
    error = nil

    User.transaction do
      existing = Authentication.lock.find_by(provider: PROVIDER, uid: sub)
      if existing
        user = existing.user
        next
      end

      user = User.new(
        email: email,
        username: attrs[:username].to_s,
        password: SecureRandom.hex(32),
        name: data["name"].presence,
        google_avatar_url: data["picture"].presence,
        gender: allowed_gender(attrs[:gender]),
        date_of_birth: parsed_date(attrs[:date_of_birth])
      )
      user.skip_confirmation!
      unless user.save
        error = user.errors.full_messages.join(", ")
        raise ActiveRecord::Rollback
      end
      Authentication.create!(user: user, provider: PROVIDER, uid: sub)
    end

    raise Error.new(error, :unprocessable_entity) if error

    user
  end

  def self.verify(credential)
    client_id = ENV["GOOGLE_CLIENT_ID"]
    if client_id.blank?
      raise Error.new("Google sign-in is not configured.", :service_unavailable)
    end
    raise Error, "Missing Google credential." if credential.blank?

    Google::Auth::IDTokens.verify_oidc(credential, aud: client_id).with_indifferent_access
  rescue Google::Auth::IDTokens::VerificationError, Google::Auth::IDTokens::KeySourceError
    raise Error, "Google sign-in failed. Please try again."
  end

  def self.verified_email?(payload)
    value = payload[:email_verified]
    value == true || value.to_s == "true"
  end

  def self.confirm!(user)
    return if user.confirmed?

    user.update!(confirmed_at: Time.current, confirmation_token: nil)
  end

  # Google's picture URLs end in a size like "=s96-c"; ask for a sharper one.
  def self.picture_url(value)
    url = value.to_s
    return nil unless url.start_with?("https://")

    url.sub(/=s\d+-c\z/, "=s256-c")
  end

  def self.store_picture!(user, picture)
    return if picture.nil? || user.google_avatar_url == picture

    user.update_column(:google_avatar_url, picture)
  end

  def self.signup_token(sub, email, name, picture)
    Rails.application.message_verifier(:google_signup).generate(
      {"sub" => sub, "email" => email, "name" => name, "picture" => picture},
      expires_in: SIGNUP_TTL,
      purpose: :google_signup
    )
  end

  def self.verify_signup_token(token)
    return nil if token.blank?

    Rails.application.message_verifier(:google_signup).verified(token, purpose: :google_signup)
  end

  def self.suggest_username(name, email)
    base = name.to_s.gsub(/[^A-Za-z0-9_-]/, "")
    base = email.to_s.split("@").first.to_s.gsub(/[^A-Za-z0-9_-]/, "") if base.length < 2
    base = "hitchhiker" if base.length < 2
    base[0, 40]
  end

  def self.allowed_gender(value)
    gender = value.to_s
    User::GENDERS.include?(gender) ? gender : nil
  end

  def self.parsed_date(value)
    return nil if value.blank?

    date = Date.iso8601(value.to_s)
    date.future? ? nil : date
  rescue ArgumentError
    nil
  end
end
