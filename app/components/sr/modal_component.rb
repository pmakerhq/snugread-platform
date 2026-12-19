module Sr
  # A centered native <dialog> opened by its trigger (stimulus-components dialog). See docs/design-system/components/Modal.md.
  class ModalComponent < ApplicationComponent
    renders_one :trigger
    renders_one :footer

    def initialize(title:, id: nil, dismissible: true, open: false)
      @title = title
      @id = id || "modal-#{SecureRandom.hex(4)}"
      @dismissible = dismissible
      @open = open
    end
  end
end
