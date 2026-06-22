class Patient
  include Mongoid::Document
  include Mongoid::Timestamps

  SEXES_AT_BIRTH = [ "Male", "Female", "Ambiguous", "Not applicable", "Other", "Unknown" ].freeze

  field :name, type: String
  field :dob, type: Date
  field :sex_at_birth, type: String

  has_many :assessments

  validates :name, presence: true
  validates :dob, presence: true
  validates :sex_at_birth, inclusion: { in: SEXES_AT_BIRTH }
end
