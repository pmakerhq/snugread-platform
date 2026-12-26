Rails.application.routes.draw do
  # Never used here, and open to anyone: it would let them write files.
  post "rails/active_storage/direct_uploads", to: ->(_env) { [ 404, {}, [] ] }

  resource :session, only: %i[ new create destroy ]
  resource :demo, only: :create
  resource :magic_link, only: %i[ new create ]
  get "magic_link/:token", to: "magic_links#show", as: :magic_link_token
  post "magic_link/:token", to: "magic_links#update"
  get "native_sign_in/:token", to: "native_sign_ins#show", as: :native_sign_in
  post "native_sign_in/:token", to: "native_sign_ins#update"
  resource :account, only: %i[ edit update ]
  resource :reader_settings, only: :update
  resources :passwords, param: :token, only: %i[ new create edit update ]
  mount Rswag::Ui::Engine => "/api-docs"
  mount Rswag::Api::Engine => "/api-docs"

  # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html

  # Reveal health status on /up that returns 200 if the app boots with no exceptions, otherwise 500.
  # Can be used by load balancers and uptime monitors to verify that the app is live.
  get "up" => "rails/health#show", as: :rails_health_check

  # Render dynamic PWA files from app/views/pwa/* (remember to link manifest in application.html.erb)
  get "manifest" => "rails/pwa#manifest", as: :pwa_manifest
  get "service-worker" => "rails/pwa#service_worker", as: :pwa_service_worker

  get "setup", to: "setup/steps#index", as: :setup_resume
  resources :setup, only: %i[ show update ], controller: "setup/steps"
  post "onboarding/skip", to: "onboarding/skips#create", as: :skip_onboarding
  resources :onboarding, only: %i[ show update ], controller: "onboarding/steps"
  get "invitations/:token", to: "invitations#edit", as: :invitation
  patch "invitations/:token", to: "invitations#update"

  namespace :account do
    resources :api_tokens, only: %i[ index create destroy ]
    resource :koreader, only: %i[ show create destroy ], controller: "koreader"
  end

  # The KOReader sync protocol, at the paths its plugin adds to the server address.
  namespace :koreader, defaults: { format: :json }, format: false do
    get "users/auth", to: "users#show"
    post "users/create", to: "users#create"
    put "syncs/progress", to: "progresses#update"
    get "syncs/progress/:document", to: "progresses#show"
  end

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resource :session, only: %i[ create destroy ]
      resource :demo_session, only: :create
      resource :magic_link, only: :create do
        post :exchange
      end
      resource :server, only: :show
      resource :me, only: %i[ show update ], controller: "me"
      resources :api_tokens, only: %i[ index create destroy ]
      resource :koreader, only: %i[ show create destroy ], controller: "koreader"
      resources :books, only: %i[ index show update destroy ] do
        member do
          get :download
          get :cover
        end
        collection do
          get :filter
          get :closest, to: "closest_books#index"
          get :search, to: "book_searches#index"
        end
        resource :cover, only: %i[ create update destroy ], controller: "book_covers"
        resource :enrichment, only: %i[ show create ], controller: "book_enrichments"
        resource :epub_diagnosis, only: :show
        resources :epub_repairs, only: :create
        resource :pdf_repair, only: %i[ show create ]
        resources :file_backups, only: :index
        resources :changes, only: :index, controller: "book_changes"
        resource :verification, only: :show, controller: "book_verifications"
        resources :duplicated_pages, only: :index
        resources :file_restores, only: :create
        resource :progress, only: %i[ show update ]
        resource :read_status, only: %i[ show update destroy ]
        resource :comic_settings, only: %i[ show update ]
        resources :dictionaries, :definitions, only: :index
        resources :shared_notes, :stopping_points, only: :index
        resource :reading_time, only: :show
        resource :readable_file, only: %i[ show create ] do
          get :download
        end
        resource :recap, only: %i[ show create ]
        resources :characters, only: :index
        resource :character, only: %i[ show create ], controller: "character"
        resource :audiobook, only: %i[ show update destroy ] do
          resources :tracks, only: :show, param: :number, controller: "audiobook_tracks"
          resource :alignment, only: %i[ create destroy ], controller: "audiobook_alignments"
        end
      end
      resources :progresses, only: :index
      resources :read_statuses, only: :index
      resources :bookmarks, only: %i[ index create update destroy ]
      resources :highlights, only: %i[ index create update destroy ] do
        collection do
          get :search
          get :export
        end
      end
      resources :returning_highlights, only: :index do
        member do
          patch :keep
          patch :dismiss
          patch :restore
        end
      end
      resources :shared_goals, only: %i[ index create destroy ] do
        resource :membership, only: %i[ update destroy ], controller: "shared_goal_memberships"
        resources :members, only: :destroy, param: :user_id, controller: "shared_goal_members"
      end
      resources :collections, only: %i[ index create update destroy ] do
        resources :books, only: %i[ update destroy ], param: :book_id, controller: "collection_books"
      end
      resources :reading_lists, only: %i[ index create update destroy ] do
        resources :books, only: %i[ update destroy ], param: :book_id, controller: "reading_list_books"
      end
      resources :libraries, only: :index do
        resources :uploads, only: :create
        resources :epub_repairs, only: :create, controller: "library_epub_repairs"
      end
      resources :series, :authors, only: %i[ index show ] do
        get :books, on: :member
      end
      resources :series, only: [] do
        get :duplicated_pages, on: :member
      end
      resources :shelves, only: :index do
        get :books, on: :member
      end
      resource :map, only: :show do
        get "areas/:id/books", action: :books, as: :area_books
      end
      resources :saved_filters, only: %i[ index show create update destroy ]
      resource :tonight, only: :show, controller: "tonight" do
        get :fits
        resource :refusals, only: %i[ create destroy ], controller: "tonight_refusals"
      end
      resource :stats, only: :show do
        get :books
        get :export
        resources :years, only: %i[ index show ], param: :year, constraints: { year: /\d{4}/ }, module: :stats
      end
      resources :epub_repairs, only: %i[ index show ]
      resources :duplicate_groups, only: %i[ index show ] do
        member do
          patch :keep
          patch :keep_only
          patch :ignore
          patch :reopen
        end
      end
      resources :reviews, only: :index do
        member do
          patch :accept
          patch :reject
        end
        patch :accept_all, on: :collection
      end
      resources :problem_files, only: :index do
        post :retry, on: :member
        post :retry_all, on: :collection
      end
      resources :bulk_operations, only: %i[ show create ]
      resource :reader_settings, only: %i[ show update ]
      namespace :admin do
        resource :activity, only: :show
        resources :failed_jobs, only: :destroy do
          post :retry, on: :member
        end
        resource :settings, only: %i[ show update ]
        resources :audiobooks, only: :index
        resources :trash, only: %i[ index destroy ] do
          post :restore, on: :member
        end
        resources :libraries, only: %i[ index show create update destroy ] do
          resource :rescan, only: :create, module: :libraries
        end
        resources :users, only: %i[ index show create update ] do
          resource :disablement, only: %i[ create destroy ], module: :users
          resource :invitation, only: :create, module: :users
          resource :invitation_link, only: :create, module: :users
        end
      end
      match "*path", to: "errors#not_found", via: :all
    end
  end

  resources :libraries, only: [] do
    resources :uploads, only: %i[ new create ]
    resources :epub_repairs, only: :create, module: :libraries
  end
  mount ResumableUpload => "/uploads", as: :resumable_uploads
  resources :epub_repairs, only: %i[ index show ]
  resource :search, only: :show do
    get :closest
  end
  resource :map, only: :show
  resources :map_areas, only: :show, path: "map/areas"

  resources :problem_files, only: :index do
    post :retry, on: :member
    post :retry_all, on: :collection
  end

  resources :reviews, only: :index, path: "review" do
    member do
      patch :accept
      patch :reject
    end
    patch :accept_all, on: :collection
  end

  resources :duplicates, only: %i[ index show ], controller: "duplicate_groups", as: :duplicate_groups do
    member do
      patch :keep
      patch :keep_only
      patch :ignore
      patch :reopen
    end
  end

  namespace :admin do
    resource :activity, only: :show
    resources :failed_jobs, only: :destroy do
      post :retry, on: :member
    end
    resource :settings, only: %i[ show update ]
    resources :trash, only: %i[ index destroy ] do
      post :restore, on: :member
    end
    resources :libraries do
      resource :rescan, only: :create, module: :libraries
    end
    resources :users, except: %i[ show destroy ] do
      resource :disablement, only: %i[ create destroy ], module: :users
      resource :invitation, only: :create, module: :users
    end
  end

  get "my_books", to: "my_books#index"
  resources :kept_books, only: :index
  resource :tonight, only: :show, controller: "tonight" do
    resource :refusals, only: %i[ create destroy ], controller: "tonight_refusals"
  end
  resources :highlights, only: :index do
    member do
      patch :keep
      patch :dismiss
      patch :restore
    end
  end
  resources :shared_goals, only: :destroy do
    resource :membership, only: %i[ update destroy ], controller: "shared_goal_memberships"
    resources :members, only: :destroy, param: :user_id, controller: "shared_goal_members"
  end
  resource :stats, only: :show do
    resources :years, only: %i[ index show ], param: :year, constraints: { year: /\d{4}/ }, module: :stats
  end
  resources :libraries, only: %i[ index show ], param: :slug
  resources :series, only: %i[ index show ] do
    get :duplicated_pages, on: :member
  end
  resources :authors, only: %i[ index show ]
  resources :bulk_operations, only: %i[ create show ]
  resources :collections do
    resources :books, only: %i[ create destroy ], controller: "collection_books"
  end
  resources :reading_lists do
    resources :items, only: %i[ create update destroy ], controller: "reading_list_items"
  end
  resources :saved_filters, only: %i[ index show create update destroy ]
  resources :shelves, only: :show
  resources :books, only: %i[ index show edit update destroy ] do
    resource :enrichment, only: :create, module: :books
    get :download, on: :member
    get :related, on: :member
    resource :reader, only: :show
    resource :progress, only: :update
    resources :annotations, only: %i[ index create update destroy ] do
      resource :share, only: %i[ show update destroy ], controller: "annotation_shares"
    end
    resource :reading_together, only: :show, controller: "reading_together"
    resources :shared_goals, only: %i[ new create ]
    resource :read_status, only: %i[ update destroy ]
    resource :comic_settings, only: :update
    resource :recap, only: %i[ show create ]
    resources :characters, only: :index
    resource :character, only: %i[ show create ], controller: "character"
    resources :bookmarks, only: %i[ index create edit update destroy ]
    resource :file, only: :show, module: :books
    resources :definitions, only: :index, module: :books
    resource :cover, only: %i[ update destroy ], module: :books
    resource :epub_diagnosis, only: :show, module: :books
    resources :epub_repairs, only: :create, module: :books
    resource :pdf_repair, only: :create, module: :books
    resources :file_restores, only: :create, module: :books
    resource :audiobook, only: %i[ show new create destroy ], module: :books do
      resources :tracks, only: :show, param: :number, controller: "audiobook_tracks"
      resource :alignment, only: %i[ create destroy ], controller: "audiobook_alignments"
    end
    get :duplicated_pages, on: :member
    resources :pages, only: %i[ index show ], param: :number, module: :books
  end

  root "home#show"
end
