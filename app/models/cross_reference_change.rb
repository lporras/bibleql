class CrossReferenceChange < ApplicationRecord
  belongs_to :cross_reference
  belongs_to :admin_user, optional: true
  after_create_commit :schedule_refresh

  private

  def schedule_refresh
    return unless Rails.env.production? && OfflinePackages.configured?

    RefreshCrossReferencePackagesJob.set(wait: 2.minutes).perform_later(id)
  end
end
