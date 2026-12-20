# Mission Control Jobs (/jobs), the raw Solid Queue dashboard behind the Activity page's "Advanced" link:
# admins only, through the app's own session, no separate password. Set on the module: the engine copies
# config.mission_control.jobs before the app's initializers run.
MissionControl::Jobs.base_controller_class = "Admin::BaseController"
MissionControl::Jobs.http_basic_auth_enabled = false
