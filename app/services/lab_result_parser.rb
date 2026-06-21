module LabResultParser
  Patient = Struct.new(:name, :dob, :sex_at_birth, keyword_init: true)
  Observation = Struct.new(:code, :value, :units, keyword_init: true)
  Assessment = Struct.new(:patient, :reference, :observations, keyword_init: true)

  class ParseError < StandardError; end
  class UnsupportedFormat < StandardError; end

  def self.resolve(format)
    const_get(format.to_s.camelize, false)
  rescue NameError
    raise UnsupportedFormat, "no parser for #{format.inspect}"
  end
end
