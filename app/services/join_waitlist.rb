class JoinWaitlist
    def initialize(restaurant:, attributes:, now: Time.current)
      @restaurant = restaurant
      @attributes = attributes
      @now = now
    end
  
    def call
      party = restaurant.parties.new(attributes)
  
      return party unless party.save
  
      ReconcileWaitlist.new(
        restaurant:,
        now:
      ).call
  
      party.reload
    end
  
    private
  
    attr_reader :restaurant, :attributes, :now
  end