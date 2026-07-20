Rails.application.routes.draw do
  root "parties#new"

  resources :parties,
            only: %i[create show],
            param: :token do
    member do
      get :status
      post :check_in
    end
  end
end