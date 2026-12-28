module Admin
  module CrossReferenceActions
    extend ActiveSupport::Concern

    included do
      before_action :select_edition
      before_action :select_source, except: :suggestions
      before_action :load_rows, only: :index
      helper_method :message

      rescue_from CrossReferences::Editor::Invalid, with: :invalid
      rescue_from ActiveRecord::RecordInvalid do
        invalid(CrossReferences::Editor::Invalid.new("invalid_form"))
      end
      rescue_from ActiveRecord::RecordNotUnique, with: :duplicate
    end

    def suggestions
      code = CrossReferences::Passage::ALIASES[CrossReferences::Passage.normalize(params[:book].to_s)]
      return render json: {} unless code

      rows = @translation.verses.joins(:book).where(books: { book_id: code })
        .order(:chapter, :verse_number).pluck(:chapter, :verse_number)
      render json: rows.group_by(&:first).transform_values { |entries| entries.map(&:last) }
    end

    def preview
      target = CrossReferences::Passage.parse(params[:target])
      return render json: { error: message(:invalid) }, status: :unprocessable_content unless @catalog.valid?(target)

      render json: { text: preview_text(target), reference: target.reference(@lang) }
    end

    def create
      editor.save(nil, attributes)
      saved
    end

    def update
      editor.save(direct.find(params[:id]), attributes)
      saved
    end

    def destroy
      editor.visibility(context.find(params[:id]), true, attributes)
      saved
    end

    def restore
      editor.visibility(context.find(params[:id]), false, attributes)
      saved
    end

    private

    def message(key, **options)
      I18n.t("references.#{key}", locale: @lang, **options)
    end

    def select_edition
      @lang = params[:lang] == "en" ? "en" : "es"
      @translations = Translation.where(language: "spa").order(:identifier)
      @translation = if params[:edition].present?
        @translations.find_by!(identifier: params[:edition])
      else
        @translations.find_by(identifier: "spa-ntbt") || @translations.first
      end
      render plain: message(:empty), status: :not_found unless @translation
    end

    def select_source
      @catalog = CrossReferences::Catalog.new(@translation)
      @input = params.fetch(:source, "GEN 1:1").to_s
      @passage = CrossReferences::Passage.parse(@input)
      unless single_verse? && @catalog.valid?(@passage)
        @passage = nil
        @error = message(:invalid)
        return render "active_admin/page/index", status: :unprocessable_content
      end
      @source = @passage.reference
      @selection = { source: @source, edition: @translation.identifier, lang: @lang, include_book: params[:include_book] }
    end

    def single_verse?
      @passage && @passage.start_chapter == @passage.end_chapter && @passage.start_verse == @passage.end_verse
    end

    def attributes
      params.permit(:target, :category, :es, :en, :approve_es, :approve_en, :ntbt_only, :lock_version, :evidence, :reason, :manual)
    end

    def editor
      CrossReferences::Editor.new(current_admin_user, @translation, @source)
    end

    def direct
      CrossReference.where(source: @source)
    end

    def context
      CrossReference.from_context(@passage.book_id, @passage.start_chapter, @passage.start_verse,
        include_book: params[:include_book] == "1")
    end

    def load_rows
      @text = preview_text(@passage)
      @groups = context.includes(:labels, :evidences, :edits).order(:target).group_by(&:target)
      return if params[:edit].blank?

      @editing = direct.includes(:labels, :evidences).find(params[:edit])
      return if @submitted && CrossReferences::Passage.parse(params[:target])&.reference != @editing.target

      @note = CrossReferences::NoteContext.for(@editing)
    end

    def preview_text(target)
      @translation.verses.joins(:book).where(books: { book_id: target.book_id })
        .where(chapter: target.start_chapter..target.end_chapter)
        .where("chapter > ? OR verse_number >= ?", target.start_chapter, target.start_verse)
        .where("chapter < ? OR verse_number <= ?", target.end_chapter, target.end_verse)
        .order(:chapter, :verse_number).limit(10).pluck(:text).join(" ")
    end

    def saved
      redirect_to admin_cross_references_path(@selection), status: :see_other, notice: message(:saved)
    end

    def invalid(exception)
      @error = message(exception.message)
      @submitted = true
      params[:edit] = params[:id] if request.patch?
      load_rows
      render "active_admin/page/index", status: :unprocessable_content
    end

    def duplicate
      invalid(CrossReferences::Editor::Invalid.new("duplicate"))
    end
  end
end
