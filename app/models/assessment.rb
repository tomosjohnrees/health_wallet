class Assessment
  include Mongoid::Document
  include Mongoid::Timestamps

  field :date, type: String
  field :reference, type: String

  belongs_to :patient

  embeds_many :observations
  accepts_nested_attributes_for :observations

  validates :patient, presence: true
  validates :reference, presence: true
end
