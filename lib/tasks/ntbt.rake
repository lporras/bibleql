namespace :ntbt do
  desc "Import NTBT study JSON after bible:import"
  task :import, [ :path ] => :environment do |_, args|
    puts "Imported #{NtbtImporter.new.import!(args.fetch(:path))} NTBT verses"
  end
end
