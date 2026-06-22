require "test_helper"

class ObservationTest < ActiveSupport::TestCase
  test "can create an observation" do
    patient = Patient.create!(name: "Test Patient", dob: Date.today, sex_at_birth: "Male")
    assessment = patient.assessments.create!(date: "2025-01-07", reference: "ASM-TEST-001")

    observation = assessment.observations.create!(code: "8867-4", value: 72.0, units: "bpm")

    assert_equal 72.0, observation.value
  end

  test "derives its name from the LOINC code" do
    assert_equal "Heart Rate", Observation.new(code: "8867-4").name
  end

  test "has no name for an unknown code" do
    assert_nil Observation.new(code: "0000-0").name
  end

  test "recognises a known LOINC code" do
    assert Observation.known_code?("8867-4")
  end

  test "does not recognise an unknown code" do
    assert_not Observation.known_code?("0000-0")
  end

  test "rejects an unknown LOINC code" do
    assert_not Observation.new(code: "0000-0", value: 1.0).valid?
  end

  test "requires a value" do
    assert_not Observation.new(code: "8867-4").valid?
  end
end
