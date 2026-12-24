module Reader
  # Selection action: the passages already read that mention the selected name. Hidden when the selection does not
  # look like a name.
  class CharacterActionComponent < ApplicationComponent
    def call
      render SelectionActionComponent.new(icon: "user", label: t("characters.select"),
        data: { controller: "reader-character", action: "reader:selection@window->reader-character#select reader-character#open" })
    end
  end
end
