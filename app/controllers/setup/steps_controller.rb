module Setup
  # First-run wizard. Its state lives in the database, so a reload, a restart or a sign-out resumes:
  # the admin account decides whether it is open at all, the first library decides which steps are
  # left, and the wizard library's setup_step (import, done; nil once finished) says where it stopped.
  class StepsController < ApplicationController
    include Wicked::Wizard
    rescue_from Wicked::Wizard::InvalidStepError, with: :render_not_found

    allow_unauthenticated_access
    skip_before_action :require_setup, :require_onboarding
    skip_before_action :setup_wizard, only: :index
    before_action :resume_session
    before_action :ensure_setup_open
    before_action :ensure_step_reachable, except: :index
    rate_limit to: 10, within: 3.minutes, only: :update, if: -> { params[:id] == "admin_account" },
               with: -> { redirect_to setup_path(:admin_account), alert: t("setup.rate_limited") }

    steps :welcome, :admin_account, :library, :import, :done

    helper_method :setup_library

    def index
      redirect_to setup_path(setup_library&.setup_step || reachable_steps.first)
    end

    def show
      @user = User.new if step == :admin_account
      @library = Library.new(kind: :managed) if step == :library
      @counts = setup_library.books.group(:status).count if step == :import
      render_wizard
    end

    def update
      send(:"update_#{step}")
    end

    private
      def update_welcome
        session[:locale] = params[:locale] if I18n.available_locales.map(&:to_s).include?(params[:locale])
        redirect_to setup_path(:admin_account)
      end

      def update_admin_account
        @user = User.create_first_admin!(params.expect(user: %i[ email_address password password_confirmation ]).merge(locale: session[:locale].presence))
        start_new_session_for @user
        redirect_to setup_path(:library), notice: t("setup.admin_created")
      rescue User::AlreadySetUp
        redirect_to new_session_path
      rescue ActiveRecord::RecordInvalid => error
        @user = error.record
        render :admin_account, status: :unprocessable_entity
      end

      def update_library
        @library = Library.new(params.expect(library: %i[ name kind path ]))
        @library.setup_step = "import"
        if @library.save
          redirect_to setup_path(:import)
        else
          render :library, status: :unprocessable_entity
        end
      end

      def update_import
        setup_library.update!(setup_step: "done")
        redirect_to setup_path(:done)
      end

      def update_done
        library = setup_library
        library.update!(setup_step: nil)
        redirect_to admin_library_path(library)
      end

      def setup_library
        @setup_library ||= Library.in_setup.first
      end

      def reachable_steps
        return %w[ welcome admin_account ] if User.none?
        return [] unless Current.user&.admin?
        return %w[ import done ] if setup_library

        Library.none? ? %w[ library ] : []
      end

      # Once an admin exists the wizard is gone for everyone but that admin finishing it.
      # The loser of a simultaneous first-admin creation is sent to sign in.
      def ensure_setup_open
        return if reachable_steps.any?

        request.get? || request.head? ? render_not_found : redirect_to(new_session_path)
      end

      def ensure_step_reachable
        redirect_to setup_path(reachable_steps.first) unless reachable_steps.include?(step.to_s)
      end
  end
end
