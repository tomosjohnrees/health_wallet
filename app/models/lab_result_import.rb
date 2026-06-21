class LabResultImport
  include Mongoid::Document
  include Mongoid::Timestamps

  STATUSES = %w[pending processing completed failed].freeze

  field :original_filename, type: String
  field :content, type: String
  field :file_format, type: String, default: "hl7"
  field :status, type: String, default: "pending"
  field :error_message, type: String

  field :patients_imported, type: Integer, default: 0
  field :assessments_imported, type: Integer, default: 0
  field :observations_imported, type: Integer, default: 0

  validates :status, inclusion: { in: STATUSES }

  STATUSES.each do |state|
    define_method("#{state}?") { status == state }
  end

  def start!
    update!(status: "processing", error_message: nil)
  end

  def complete!(patients_imported: 0, assessments_imported: 0, observations_imported: 0)
    update!(
      status: "completed",
      error_message: nil,
      patients_imported: patients_imported,
      assessments_imported: assessments_imported,
      observations_imported: observations_imported
    )
  end

  def fail!(message)
    update!(status: "failed", error_message: message)
  end
end
