module CrossReferences
  class Editor
    class Invalid < StandardError; end

    def initialize(admin, translation, source)
      @admin = admin
      @catalog = Catalog.new(translation)
      @source = source
    end

    def save(record, attributes)
      target = Passage.parse(attributes[:target])
      raise Invalid, :invalid unless @catalog.valid?(target)
      raise Invalid, :self_link if target.reference == @source

      CrossReference.transaction do
        if record && record.target != target.reference
          # Preserve evidence for the original link. A corrected target is a new manual assertion.
          if restricted_replacement?(record, attributes)
            raise Invalid, :restricted_target
          end
          change(record, "replace", attributes) { record.hidden = true }
          record = nil
        end
        record ||= CrossReference.new(source: @source, target: target.reference)
        raise Invalid, :duplicate if record.new_record? && CrossReference.exists?(source: @source, target: target.reference)

        change(record, record.new_record? ? "create" : "edit", attributes) do
          record.category = attributes.fetch(:category, "RELATED")
          update_labels(record, attributes)
          if record.new_record? || attributes[:manual] == "1" && record.evidences.none? { |e| e.dataset == "bibleql" }
            record.evidences.build(origin: "MANUAL", dataset: "bibleql")
          end
        end
      end
    end

    def visibility(record, hidden, attributes)
      change(record, hidden ? "hide" : "restore", attributes) do
        if record.source != @source
          record.excluded_sources = hidden ? record.excluded_sources | [ @source ] : record.excluded_sources - [ @source ]
        elsif attributes[:evidence].present?
          record.evidences.find(attributes[:evidence]).update!(hidden: hidden)
        else
          record.hidden = hidden
        end
      end
    end

    private

    def update_labels(record, attributes)
      %w[es en].each do |locale|
        next unless attributes.key?(locale)

        label = record.labels.find { |item| item.locale == locale } || record.labels.build(locale: locale)
        description = attributes[locale].strip
        if description.empty?
          label.persisted? ? label.destroy! : record.labels.delete(label)
        else
          label.ntbt_only = restricted?(record, label, description, attributes) if locale == "es"
          label.assign_attributes(description: description, approved: attributes["approve_#{locale}"] == "1")
        end
      end
    end

    def restricted_replacement?(record, attributes)
      text = attributes[:es].to_s.strip
      return false if text.empty?

      attributes[:ntbt_only] == "1" || record.labels.any? { |label| label.ntbt_only && label.description == text } ||
        NoteContext.for(record)&.suggestion == text
    end

    def restricted?(record, label, description, attributes)
      return true if attributes[:ntbt_only] == "1"
      return true if label.ntbt_only && (description == label.description || !attributes.key?(:ntbt_only))

      record.persisted? && NoteContext.for(record)&.suggestion == description
    end

    def change(record, action, attributes)
      CrossReference.transaction do
        unless record.new_record?
          record.lock!
          raise Invalid, :stale unless record.lock_version.to_s == attributes[:lock_version].to_s
        end
        previous = snapshot(record)
        yield
        record.updated_at = Time.current
        record.save!
        record.labels.each { |label| label.save! if label.description.present? && !label.destroyed? }
        record.edits.create!(admin_user: @admin, action: action, details: {
          before: previous, after: snapshot(record.reload), reason: attributes[:reason].to_s.first(300), context: @source
        })
      end
    end

    def snapshot(record)
      { target: record.target, hidden: record.hidden, category: record.category, exclusions: record.excluded_sources,
        labels: record.labels.map { |l| [ l.locale, l.description, l.approved, l.ntbt_only ] },
        sources: record.evidences.map { |e| [ e.origin, e.hidden ] } }
    end
  end
end
