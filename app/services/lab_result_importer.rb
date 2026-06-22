class LabResultImporter
  def self.call(import)
    new(import).call
  end

  def initialize(import)
    @import = import
    @patients = Set.new
    @assessments = 0
    @observations = 0
    @skipped = 0
    @skipped_codes = Set.new
  end

  def call
    parser.call(@import.content).each { |parsed| import_assessment(parsed) }

    {
      patients_imported: @patients.size,
      assessments_imported: @assessments,
      observations_imported: @observations,
      observations_skipped: @skipped,
      skipped_codes: @skipped_codes.to_a
    }
  end

  private

  def parser
    LabResultParser.resolve(@import.file_format)
  end

  def import_assessment(parsed)
    patient = find_or_create_patient(parsed.patient)
    assessment = find_or_create_assessment(patient, parsed.reference)
    parsed.observations.each { |observation| upsert_observation(assessment, observation) }
    assessment.save!
  end

  def find_or_create_patient(parsed)
    patient = Patient.find_or_create_by!(
      name: parsed.name,
      dob: parsed.dob,
      sex_at_birth: parsed.sex_at_birth
    )
    @patients << patient.id
    patient
  end

  def find_or_create_assessment(patient, reference)
    @assessments += 1
    patient.assessments.find_or_create_by!(reference: reference)
  end

  def upsert_observation(assessment, parsed)
    unless Observation.known_code?(parsed.code)
      @skipped += 1
      @skipped_codes << parsed.code
      return
    end

    @observations += 1
    observation = assessment.observations.find_or_initialize_by(code: parsed.code)
    observation.assign_attributes(value: parsed.value, units: parsed.units)
  end
end
