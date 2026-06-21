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
  field :observations_skipped, type: Integer, default: 0
  field :skipped_codes, type: Array, default: []

  validates :status, inclusion: { in: STATUSES }
  validate :file_must_be_present

  def file=(upload)
    return if upload.blank?

    self.original_filename = upload.original_filename
    self.content = upload.read.force_encoding(Encoding::UTF_8)
  end

  STATUSES.each do |state|
    define_method("#{state}?") { status == state }
  end

  def start!
    update!(status: "processing", error_message: nil)
  end

  def complete!(patients_imported: 0, assessments_imported: 0, observations_imported: 0, observations_skipped: 0, skipped_codes: [])
    update!(
      status: "completed",
      error_message: nil,
      patients_imported: patients_imported,
      assessments_imported: assessments_imported,
      observations_imported: observations_imported,
      observations_skipped: observations_skipped,
      skipped_codes: skipped_codes
    )
  end

  def fail!(message)
    update!(status: "failed", error_message: message)
  end

  private

  def file_must_be_present
    errors.add(:base, "Please choose a file to upload.") if content.blank?
  end
end
