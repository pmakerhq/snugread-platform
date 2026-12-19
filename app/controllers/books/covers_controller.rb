module Books
  class CoversController < ApplicationController
    before_action :require_admin_action
    before_action :set_book

    # An uploaded image, or source=file to take the cover from the book file again.
    def update
      if params[:source] == "file"
        @book.unlock_metadata("cover")
        @book.save!
        BookAnalysisJob.perform_later(@book)
        redirect_to edit_book_path(@book), notice: t(".from_file")
      else
        replace_cover
      end
    end

    def destroy
      @book.remove_cover
      redirect_to edit_book_path(@book), notice: t(".removed")
    end

    private
      def set_book
        @book = Book.find(params[:book_id])
      end

      # Nothing is saved unless the image passes Book's cover validations (type sniffed from the bytes, size, dimensions).
      def replace_cover
        upload = params.dig(:book, :cover)
        @book.replace_cover(upload) if upload.respond_to?(:content_type)
        if upload.respond_to?(:content_type) && @book.save(context: :user_edit)
          redirect_to edit_book_path(@book), notice: t("books.covers.update.replaced")
        else
          @cover_errors = upload.respond_to?(:content_type) ? @book.errors.full_messages_for(:cover) : [ t("books.covers.update.missing") ]
          @book.reload
          @form = Books::MetadataForm.new(@book)
          render "books/edit", status: :unprocessable_content
        end
      end
  end
end
