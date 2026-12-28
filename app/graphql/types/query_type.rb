# frozen_string_literal: true

module Types
  class QueryType < Types::BaseObject
    description "The BibleQL read API. Every field is a query entry point; all requests require an API key."

    field :node, Types::NodeType, null: true, description: "Fetches an object given its ID." do
      argument :id, ID, required: true, description: "ID of the object."
    end

    def node(id:)
      context.schema.object_from_id(id, context)
    end

    field :nodes, [ Types::NodeType, null: true ], null: true, description: "Fetches a list of objects given a list of IDs." do
      argument :ids, [ ID ], required: true, description: "IDs of the objects."
    end

    def nodes(ids:)
      ids.map { |id| context.schema.object_from_id(id, context) }
    end

    field :cross_references, Types::CrossReferenceType.connection_type, null: false,
      default_page_size: 20, max_page_size: 50,
      description: "Related passages for Spanish Bibles. Omit chapter for book introductions, or verse for the entire chapter." do
      argument :translation, String, required: true, description: "Bible identifier such as spa-ntbt."
      argument :book, String, required: true, description: "Canonical source book code such as GEN."
      argument :chapter, Integer, required: false, description: "Source chapter."
      argument :verse, Integer, required: false, description: "Source verse. Requires chapter."
      argument :include_book_introduction, Boolean, required: false, default_value: false,
        description: "Merge book introduction citations with the requested chapter or verse."
      argument :locale, Types::CrossReferenceLocaleType, required: false, default_value: "es",
        description: "Interface language. Does not switch translations."
    end

    def cross_references(translation:, **options)
      bible = Translation.find_by!(identifier: translation)
      CrossReferences::Lookup.new(bible).call(**options.compact)
    rescue ArgumentError => error
      raise GraphQL::ExecutionError, error.message
    end

    field :translations, [ Types::TranslationType ], null: false,
      description: "List all available Bible translations"
    def translations
      Translation.order(:identifier)
    end

    field :translation, Types::TranslationType, null: false,
      description: "Get a single translation by identifier" do
      argument :identifier, String, required: true,
        description: "Translation identifier (e.g. 'eng-web', 'spa-bes')"
    end
    def translation(identifier:)
      Translation.find_by!(identifier: identifier)
    end

    field :books, [ Types::BookType ], null: false,
      description: "List all canonical books in order"
    def books
      Book.order(:position)
    end

    LanguageData = Struct.new(:code, :translation_count, keyword_init: true)

    field :languages, [ Types::LanguageType ], null: false,
      description: "List all languages that have at least one translation"
    def languages
      Translation.group(:language).count.map do |lang, count|
        LanguageData.new(code: lang, translation_count: count)
      end
    end

    field :passage, Types::PassageType, null: false,
      description: "Look up a Bible passage by reference" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-bes')"
      argument :reference, String, required: true,
        description: "Bible reference (e.g. 'John 3:16', 'Mateo 28:18-20')"
    end
    def passage(translation:, reference:)
      PassageLookup.new(translation_identifier: translation, reference: reference).call
    end

    field :chapter, [ Types::VerseType ], null: false,
      description: "Get all verses in a chapter" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-rv1909')"
      argument :book, String, required: true, description: "Book ID (e.g. 'MAT') or localized name (e.g. 'Mateo')"
      argument :chapter, Integer, required: true, description: "Chapter number, starting at 1"
    end
    def chapter(translation:, book:, chapter:)
      t = Translation.find_by!(identifier: translation)
      book_record = find_book(t, book)
      Verse.includes(:book)
        .where(translation: t, book: book_record, chapter: chapter)
        .order(:verse_number)
    end

    field :verse, Types::VerseType, null: false,
      description: "Get a single verse" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-rv1909')"
      argument :book, String, required: true, description: "Book ID or localized name"
      argument :chapter, Integer, required: true, description: "Chapter number, starting at 1"
      argument :verse, Integer, required: true, description: "Verse number within the chapter, starting at 1"
    end
    def verse(translation:, book:, chapter:, verse:)
      t = Translation.find_by!(identifier: translation)
      book_record = find_book(t, book)
      Verse.includes(:book)
        .find_by!(translation: t, book: book_record, chapter: chapter, verse_number: verse)
    end

    field :random_verse, Types::VerseType, null: false,
      description: "Get a random Bible verse" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-bes')"
      argument :testament, String, required: false,
        description: "Filter by testament: 'OT' (Old Testament) or 'NT' (New Testament)"
      argument :books, String, required: false,
        description: "Comma-separated list of book IDs or localized names (e.g. 'GEN,EXO' or 'Mateo,Juan')"
    end
    def random_verse(translation:, testament: nil, books: nil)
      t = Translation.find_by!(identifier: translation)
      scope = Verse.includes(:book).where(translation: t)

      if books.present?
        book_identifiers = books.split(",").map(&:strip)
        book_records = book_identifiers.map { |b| find_book(t, b) }
        scope = scope.where(book: book_records)
      elsif testament.present?
        testament_value = testament.upcase
        unless %w[OT NT].include?(testament_value)
          raise GraphQL::ExecutionError, "Testament must be 'OT' or 'NT'"
        end
        scope = scope.joins(:book).where(books: { testament: testament_value })
      end

      scope.order("RANDOM()").first ||
        raise(ActiveRecord::RecordNotFound, "No verses found for the given filters")
    end

    field :search, [ Types::VerseType ], null: false,
      description: "Search verses by text content" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-rv1909')"
      argument :query, String, required: true,
        description: "Text to match. Case-insensitive substring match — no stemming, so 'love' will not match 'loved'. Use concordance for stemmed, exhaustive lookup."
      argument :limit, Integer, required: false, default_value: 25,
        description: "Max results to return. Capped at 100."
    end
    def search(translation:, query:, limit:)
      t = Translation.find_by!(identifier: translation)
      Verse.includes(:book)
        .where(translation: t)
        .where("text ILIKE ?", "%#{Verse.sanitize_sql_like(query)}%")
        .order(:book_id, :chapter, :verse_number)
        .limit([ limit, 100 ].min)
    end

    field :verse_of_the_day, Types::PassageType, null: false,
      description: "Get the verse of the day for a given date" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-bes')"
      argument :date, GraphQL::Types::ISO8601Date, required: false,
        description: "Date for the verse of the day (defaults to today, format: YYYY-MM-DD)"
    end
    def verse_of_the_day(translation:, date: nil)
      VerseOfTheDayLookup.new(
        translation_identifier: translation,
        date: date || Date.current
      ).call
    end

    field :semantic_search, [ Types::SemanticSearchResultType ], null: false,
      description: "Search verses by semantic meaning using AI embeddings" do
      argument :query, String, required: true, description: "Natural language search query (e.g. 'fe y esperanza', 'perdón')"
      argument :translation, String, required: false, default_value: "spa-rv1909",
        description: "Translation identifier (currently only spa-rv1909 has embeddings)"
      argument :limit, Integer, required: false, default_value: 10,
        description: "Max number of results (max 50)"
    end
    def semantic_search(query:, translation:, limit:)
      t = Translation.find_by!(identifier: translation)
      query_embedding = EmbeddingService.embed(query)
      limit = [ limit, 50 ].min

      Verse.includes(:book, :translation)
        .where(translation: t)
        .with_embedding
        .nearest_neighbors(:embedding, query_embedding, distance: "cosine")
        .first(limit)
        .map { |verse| { verse: verse, similarity: (1.0 - verse.neighbor_distance).round(4) } }
    end

    field :bible_index, [ Types::LocalizedBookType ], null: false,
      description: "Get the structural hierarchy of books and chapters for a translation" do
      argument :translation, String, required: false, default_value: "eng-web",
        description: "Translation identifier (e.g. 'eng-web', 'spa-bes')"
    end
    def bible_index(translation:)
      t = Translation.find_by!(identifier: translation)
      BibleIndexBuilder.new(translation: t).call
    end

    CONCORDANCE_COMPLEXITY_DIVISOR = 5

    field :concordance, Types::ConcordanceConnectionType, null: false, connection: false,
      description: "Exhaustive, canonically-ordered occurrences of a word, with per-book/testament " \
                   "aggregates and KWIC context. Unlike `search`, this never ranks or truncates by relevance.",
      complexity: ->(_ctx, args, child_complexity) {
        first = (args[:first] || ConcordanceLookup::DEFAULT_PAGE_SIZE).clamp(1, ConcordanceLookup::MAX_PAGE_SIZE)
        (first * child_complexity) / CONCORDANCE_COMPLEXITY_DIVISOR
      } do
      argument :translation, String, required: true, description: "Translation identifier (e.g. 'spa-rv1909')"
      argument :word, String, required: true,
        description: "Word to look up (matched via the translation's stemming dictionary when available; see hasStemming)"
      argument :book, String, required: false,
        description: "Canonical book id (e.g. 'PSA') or localized book name (e.g. 'Salmos')"
      argument :testament, Types::TestamentType, required: false,
        description: "Restrict to one testament. Combines with `book` as an AND filter."
      argument :first, Integer, required: false, default_value: ConcordanceLookup::DEFAULT_PAGE_SIZE,
        description: "Max occurrences per page. Clamped to 1..100."
      argument :after, String, required: false, description: "Opaque cursor from a previous page's pageInfo.endCursor"
    end
    def concordance(translation:, word:, first:, book: nil, testament: nil, after: nil)
      t = Translation.find_by!(identifier: translation)
      word = word.to_s.strip
      raise GraphQL::ExecutionError, "word must not be blank" if word.blank?
      raise GraphQL::ExecutionError, "word must be 100 characters or fewer" if word.length > 100
      if t.concordance_indexed_at.nil?
        raise GraphQL::ExecutionError, "Translation '#{translation}' has not been indexed for concordance yet. Run: rake \"concordance:index[#{translation}]\""
      end

      book_record = book.present? ? find_book(t, book) : nil
      first = first.clamp(1, ConcordanceLookup::MAX_PAGE_SIZE)

      ConcordanceLookup.new(translation: t, word: word, book: book_record, testament: testament)
        .call(first: first, after: after)
    end

    field :concordance_index, [ Types::ConcordanceIndexEntryType ], null: false,
      description: "Alphabetical word frequency index for a translation." do
      argument :translation, String, required: true,
        description: "Translation identifier. Must already be indexed — see rake concordance:index."
      argument :prefix, String, required: false, description: "Only words starting with this prefix (case-insensitive)"
      argument :min_occurrences, Integer, required: false, default_value: 1,
        description: "Skip words occurring fewer times than this across the translation"
      argument :first, Integer, required: false, default_value: ConcordanceWordIndexLookup::DEFAULT_PAGE_SIZE,
        description: "Max entries to return. Clamped to 1..200."
    end
    def concordance_index(translation:, first:, prefix: nil, min_occurrences: 1)
      t = Translation.find_by!(identifier: translation)
      if t.concordance_indexed_at.nil?
        raise GraphQL::ExecutionError, "Translation '#{translation}' has not been indexed for concordance yet. Run: rake \"concordance:index[#{translation}]\""
      end

      ConcordanceWordIndexLookup.new(translation: t, prefix: prefix, min_occurrences: min_occurrences)
        .call(first: first)
    end

    field :background_images, Types::BackgroundImageSearchType, null: false, installation_only: true,
      description: "Search Unsplash for background photos (proxied: clients never hold an Unsplash key). " \
        "Results are cached for 12 hours per query and page. Unsplash failures return an empty list " \
        "with errorCode set rather than a GraphQL error." do
      argument :query, String, required: true, description: "Search words (e.g. 'sunrise', 'mountains')"
      argument :page, Integer, required: false, default_value: 1, description: "Page number. Clamped to 1..100."
      argument :per_page, Integer, required: false, default_value: BackgroundImageSearch::DEFAULT_PER_PAGE,
        description: "Results per page. Clamped to 1..30."
    end
    def background_images(query:, page:, per_page:)
      unless context[:current_api_key]
        raise GraphQL::ExecutionError.new("Invalid or missing API key", extensions: { "code" => "UNAUTHENTICATED" })
      end

      BackgroundImageSearch.new(query: query, page: page, per_page: per_page).call
    rescue BackgroundImageSearch::InvalidQuery => e
      raise GraphQL::ExecutionError.new(e.message, extensions: { "code" => "INVALID_INPUT" })
    end

    private

    def find_book(translation, book_identifier)
      # Try by book_id first, then by localized name
      Book.find_by(book_id: book_identifier) ||
        translation.book_names
          .joins(:book)
          .where("LOWER(book_names.name) = ?", book_identifier.downcase)
          .first&.book ||
        raise(ActiveRecord::RecordNotFound, "Book '#{book_identifier}' not found")
    end
  end
end
