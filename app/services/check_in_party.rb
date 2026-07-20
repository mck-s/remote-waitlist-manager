class CheckInParty
    class InvalidStatus < StandardError; end
  
    def initialize(party:, now: Time.current)
      @party = party
      @now = now
    end
  
    def call
      party.restaurant.with_lock do
        party.reload
  
        raise InvalidStatus, "Party must be ready to check in" unless party.ready?
        if party.party_size > party.restaurant.available_seats
          raise InvalidStatus, "Party does not fit available capacity"
        end
  
        party.update!(
          status: :in_service,
          checked_in_at: now,
          completes_at: now + party.service_duration
        )
      end
  
      ReconcileWaitlist.new(
        restaurant: party.restaurant,
        now:
      ).call
  
      party.reload
    end
  
    private
  
    attr_reader :party, :now
  end
