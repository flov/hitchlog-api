Rails.application.routes.draw do
  devise_for :users, controllers: {
    sessions: "users/sessions",
    registrations: "users/registrations",
    passwords: "users/passwords"
  }

  resources :statistics, only: [] do
    collection do
      get :top_10
      get :age_for_trips
      get :users_by_gender
      get :waiting_time
      get :overview
    end
  end
  resources :tags, only: :index
  resources :rides do
    member do
      put :like
    end
  end
  resources :posts do
    member do
      post :create_comment
    end
  end
  post "users/token/refresh", to: "users/tokens#refresh"
  post "users/auth/google", to: "users/google_auth#create"
  post "users/auth/google/complete", to: "users/google_auth#complete"

  resources :users do
    member do
      get :profile
      get :geomap
      post :send_message
    end
    collection do
      post :confirm
      get :me
    end
  end
  resources :trips do
    collection do
      get :latest
    end
    member do
      post :create_comment
    end
  end
  post "mails/contact_form", to: "mails#contact_form"
  get "data/country_map", to: "data#country_map"
  get "data/trips_count", to: "data#trips_count"
  get "data/written_stories", to: "data#written_stories"
  get "data/countries", to: "data#countries"
end
