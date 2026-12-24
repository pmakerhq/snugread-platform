# The ETags of the API follow the templates (Api::V1::BaseController), partials included: jbuilder has what it takes to
# find them, but does not register it.
ActiveSupport.on_load(:action_view) do
  require "action_view/dependency_tracker"
  ActionView::DependencyTracker.register_tracker :jbuilder, Jbuilder::DependencyTracker
end
