class LabResultImportJob < ApplicationJob
  queue_as :default

  def perform(import_id)
    import = LabResultImport.find(import_id)
    import.start!
    import.complete!(**LabResultImporter.call(import))
  rescue StandardError => e
    import&.fail!(e.message)
  end
end
