namespace :cross_references do
  desc "Read the matching NTBT study JSON. DRY_RUN=1 prints counts without writes"
  task :import, [ :path ] => :environment do |_, args|
    path = args[:path].presence || abort("Pass the path to NTBT.json")
    puts CrossReferences::Importer.new.call(path, dry_run: ENV["DRY_RUN"] == "1").inspect
  end

  desc "Add a bilingual example to the local development database"
  task demo: :environment do
    abort "Development only" unless Rails.env.development?
    CrossReference.transaction do
      row = CrossReference.find_or_create_by!(source: "GEN 26:5", target: "ROM 4:1-5")
      row.evidences.find_or_create_by!(origin: "MANUAL", dataset: "bibleql")
      { es: "Abraham y la justicia por la fe", en: "Abraham and righteousness by faith" }.each do |locale, text|
        row.labels.find_or_create_by!(locale: locale.to_s) do |label|
          label.assign_attributes(description: text, approved: true)
        end
      end
    end
    puts "GEN 26:5 → ROM 4:1-5"
  end
end
