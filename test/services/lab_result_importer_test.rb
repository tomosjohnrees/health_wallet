require "test_helper"

class LabResultImporterTest < ActiveSupport::TestCase
  SINGLE = <<~HL7
    John Doe|1985-03-15|M|REF-2024-001
    8480-6|120|mmHg
    8462-4|80|mmHg
  HL7

  MULTI = <<~HL7
    John Doe|1985-03-15|M|REF-2024-003
    2093-3|190|mg/dL
    Jane Smith|1990-07-22|F|REF-2024-004
    8480-6|118|mmHg
    8462-4|78|mmHg
  HL7

  def import(content)
    LabResultImporter.call(LabResultImport.create!(content: content))
  end

  test "creates a patient" do
    import(SINGLE)
    assert_equal 1, Patient.where(name: "John Doe", dob: Date.new(1985, 3, 15), sex_at_birth: "Male").count
  end

  test "creates an assessment under the patient" do
    import(SINGLE)
    assert_equal "REF-2024-001", Patient.first.assessments.first.reference
  end

  test "creates the observations on the assessment" do
    import(SINGLE)
    assert_equal %w[8480-6 8462-4], Patient.first.assessments.first.observations.map(&:code)
  end

  test "stores the observation value and units" do
    import(SINGLE)
    observation = Patient.first.assessments.first.observations.first
    assert_equal [120.0, "mmHg"], [observation.value, observation.units]
  end

  test "reuses an existing patient" do
    import(SINGLE)
    import(SINGLE)
    assert_equal 1, Patient.count
  end

  test "reuses an existing assessment by reference" do
    import(SINGLE)
    import(SINGLE)
    assert_equal 1, Patient.first.assessments.count
  end

  test "updates an existing observation by code" do
    import(SINGLE)
    import("John Doe|1985-03-15|M|REF-2024-001\n8480-6|130|kPa")
    observation = Patient.first.assessments.first.observations.find_by(code: "8480-6")
    assert_equal [130.0, "kPa"], [observation.value, observation.units]
  end

  test "does not duplicate an observation on re-import" do
    import(SINGLE)
    import(SINGLE)
    assert_equal 2, Patient.first.assessments.first.observations.count
  end

  test "counts the patients imported" do
    assert_equal 2, import(MULTI)[:patients_imported]
  end

  test "counts the assessments imported" do
    assert_equal 2, import(MULTI)[:assessments_imported]
  end

  test "counts the observations imported" do
    assert_equal 3, import(MULTI)[:observations_imported]
  end

  test "raises on invalid content" do
    assert_raises(LabResultParser::ParseError) { import("8480-6|120|mmHg") }
  end

  test "raises on an unsupported file format" do
    unsupported = LabResultImport.create!(content: SINGLE, file_format: "csv")
    assert_raises(LabResultParser::UnsupportedFormat) { LabResultImporter.call(unsupported) }
  end
end
