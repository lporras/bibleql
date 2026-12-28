class RefreshCrossReferencePackagesJob < ApplicationJob
  queue_as :default

  def perform(change_id)
    # Let the last edit in a burst trigger one digest check per eligible edition.
    return unless OfflinePackages.configured?
    return if CrossReferenceChange.where("id > ?", change_id).exists?

    Translation.offline_downloadable.where(language: "spa").find_each do |translation|
      OfflinePackages.enqueue_export(translation)
    end
  end
end
