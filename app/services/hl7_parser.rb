class Hl7Parser
  SEX_AT_BIRTH = {
    "M" => "Male",
    "F" => "Female",
    "A" => "Ambiguous",
    "N" => "Not applicable",
    "O" => "Other",
    "U" => "Unknown"
  }.freeze

  ParsedPatient = Struct.new(:name, :dob, :sex_at_birth, keyword_init: true)
  ParsedObservation = Struct.new(:code, :value, :units, keyword_init: true)
  ParsedAssessment = Struct.new(:patient, :reference, :observations, keyword_init: true)

  class ParseError < StandardError; end

  def self.call(content)
    new(content).parse
  end

  def initialize(content)
    @content = content.to_s
  end

  def parse
    rows = @content.each_line.map { |line| line.strip.split("|") }.reject(&:empty?)
    raise ParseError, "file must start with a patient" unless patient_header?(rows.first)

    rows.slice_before { |row| patient_header?(row) }.map { |header, *body| assessment(header, body) }
  end

  private

  def patient_header?(row)
    row&.size == 4
  end

  def assessment(header, observation_rows)
    name, dob, sex_code, reference = header

    ParsedAssessment.new(
      patient: ParsedPatient.new(name: name, dob: date(dob), sex_at_birth: sex(sex_code)),
      reference: reference,
      observations: observation_rows.map { |row| observation(row) }
    )
  end

  def observation(row)
    raise ParseError, "expected 'code|result|units', got #{row.join('|').inspect}" unless row.size == 3

    code, result, units = row
    ParsedObservation.new(code: code, value: number(result), units: units)
  end

  def sex(code)
    SEX_AT_BIRTH.fetch(code) { raise ParseError, "unknown sex at birth: #{code.inspect}" }
  end

  def date(value)
    Date.iso8601(value)
  rescue ArgumentError
    raise ParseError, "invalid date of birth: #{value.inspect}"
  end

  def number(value)
    Float(value)
  rescue ArgumentError
    raise ParseError, "invalid observation value: #{value.inspect}"
  end
end
