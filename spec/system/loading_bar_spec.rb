require "rails_helper"

RSpec.describe "Page loading bar", type: :system do
  # Turbo injects its own blue bar style: ours must win in every theme.
  it "takes the accent color of the theme" do
    create(:user)
    visit new_session_path
    colors = page.evaluate_script(<<~JS)
      (() => {
        window.Turbo.session.adapter.progressBar.show()
        const element = document.querySelector(".turbo-progress-bar")
        return ["light", "dark", "sepia"].map(theme => {
          document.documentElement.dataset.theme = theme
          return getComputedStyle(element).backgroundColor
        })
      })()
    JS

    expect(colors).to eq([ "rgb(194, 51, 26)", "rgb(255, 122, 92)", "rgb(168, 52, 26)" ])
  end
end
