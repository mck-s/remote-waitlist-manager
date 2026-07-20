class Restaurant < ApplicationRecord
    CAPACITY = 10
  
    has_many :parties, dependent: :restrict_with_exception
  
    def occupied_seats
      parties.in_service.sum(:party_size)
    end
  
    def available_seats
      CAPACITY - occupied_seats
    end
  end
