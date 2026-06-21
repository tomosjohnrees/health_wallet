require "test_helper"

class Hl7ParserTest < ActiveSupport::TestCase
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

  test "returns one assessment per header line" do
    assert_equal 2, Hl7Parser.call(MULTI).size
  end

  test "reads the patient name" do
    assert_equal "John Doe", Hl7Parser.call(SINGLE).first.patient.name
  end

  test "parses the date of birth into a Date" do
    assert_equal Date.new(1985, 3, 15), Hl7Parser.call(SINGLE).first.patient.dob
  end

  test "maps the sex at birth to the domain value" do
    assert_equal "Male", Hl7Parser.call(SINGLE).first.patient.sex_at_birth
  end

  test "maps a female sex code" do
    assert_equal "Female", Hl7Parser.call(MULTI).last.patient.sex_at_birth
  end

  test "maps the unknown sex code to a domain value" do
    assert_equal "Unknown", Hl7Parser.call("John|1985-03-15|U|REF-1").first.patient.sex_at_birth
  end

  test "raises on an unrecognised sex code" do
    assert_raises(Hl7Parser::ParseError) { Hl7Parser.call("John|1985-03-15|X|REF-1") }
  end

  test "reads the assessment reference" do
    assert_equal "REF-2024-001", Hl7Parser.call(SINGLE).first.reference
  end

  test "groups observations under their header" do
    assert_equal 2, Hl7Parser.call(SINGLE).first.observations.size
  end

  test "reads the observation code" do
    assert_equal "8480-6", Hl7Parser.call(SINGLE).first.observations.first.code
  end

  test "parses the observation value into a Float" do
    assert_equal 120.0, Hl7Parser.call(SINGLE).first.observations.first.value
  end

  test "reads the observation units" do
    assert_equal "mmHg", Hl7Parser.call(SINGLE).first.observations.first.units
  end

  test "assigns observations to the most recent patient" do
    assert_equal "Jane Smith", Hl7Parser.call(MULTI).last.patient.name
  end

  test "ignores blank lines" do
    assert_equal 1, Hl7Parser.call("John Doe|1985-03-15|M|REF-1\n\n8480-6|120|mmHg\n").size
  end

  test "raises when an observation precedes any patient" do
    assert_raises(Hl7Parser::ParseError) { Hl7Parser.call("8480-6|120|mmHg") }
  end

  test "raises on a line with the wrong field count" do
    assert_raises(Hl7Parser::ParseError) { Hl7Parser.call("only|two") }
  end

  test "raises on a non-numeric observation value" do
    assert_raises(Hl7Parser::ParseError) { Hl7Parser.call("John|1985-03-15|M|REF-1\n8480-6|high|mmHg") }
  end

  test "raises on an invalid date of birth" do
    assert_raises(Hl7Parser::ParseError) { Hl7Parser.call("John|not-a-date|M|REF-1") }
  end

  test "raises when the content is empty" do
    assert_raises(Hl7Parser::ParseError) { Hl7Parser.call("") }
  end
end
