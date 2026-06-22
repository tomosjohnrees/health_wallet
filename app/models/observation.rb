class Observation
  include Mongoid::Document
  include Mongoid::Timestamps

  LOINC_NAMES = {
    "8480-6" => "Blood Pressure (Systolic)",
    "8462-4" => "Blood Pressure (Diastolic)",
    "8867-4" => "Heart Rate",
    "8310-5" => "Body Temperature",
    "9279-1" => "Respiratory Rate",
    "2708-6" => "Oxygen Saturation",
    "29463-7" => "Body Weight",
    "8302-2" => "Body Height",
    "2339-0" => "Blood Glucose",
    "2093-3" => "Cholesterol"
  }.freeze

  field :code, type: String
  field :value, type: Float
  field :units, type: String

  embedded_in :assessment

  validates :code, inclusion: { in: LOINC_NAMES.keys }
  validates :value, presence: true, numericality: true

  def self.known_code?(code)
    LOINC_NAMES.key?(code)
  end

  def name
    LOINC_NAMES[code]
  end
end
