class Party < ApplicationRecord
  SERVICE_SECONDS_PER_PERSON = 3

  belongs_to :restaurant

  enum :status, {
    waiting: 0,
    ready: 1,
    in_service: 2,
    completed: 3
  }

  normalizes :name, with: ->(value) { value.strip }

  validates :public_token, presence: true, uniqueness: true
  validates :name, presence: true, length: { maximum: 100 }
  validates :party_size,
            numericality: {
              only_integer: true,
              greater_than_or_equal_to: 1,
              less_than_or_equal_to: Restaurant::CAPACITY
            }

  scope :in_queue_order, -> { order(:joined_at, :id) }
  scope :current, -> { where.not(status: :completed) }

  before_validation :assign_public_token, on: :create
  before_validation :assign_joined_at, on: :create

  def service_duration
    party_size * SERVICE_SECONDS_PER_PERSON.seconds
  end

  private

  def assign_public_token
    self.public_token ||= SecureRandom.urlsafe_base64(24)
  end

  def assign_joined_at
    self.joined_at ||= Time.current
  end
end
