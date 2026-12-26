namespace :ntbt do
  desc "Import NTBT study JSON after bible:import"
  task :import, [ :path ] => :environment do |_, args|
    puts "Imported #{NtbtImporter.new.import!(args.fetch(:path))} NTBT verses"
  end

  desc "Download NTBT temporarily, import it and rebuild its concordance"
  task sync: :environment do
    if Rails.env.production? && ENV["DATABASE_URL"].blank?
      abort "Set DATABASE_URL to the external PostgreSQL URL before running ntbt:sync"
    end

    count = NtbtImporter.new.import_latest!
    puts "Imported #{count} NTBT verses"
    Rake::Task["concordance:index"].invoke(NtbtImporter::IDENTIFIER)
  end
end
