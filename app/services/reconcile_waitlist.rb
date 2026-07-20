class ReconcileWaitlist
    def initialize(restaurant:, now: Time.current)
      @restaurant = restaurant
      @now = now
    end
  
    def call
      restaurant.with_lock do
        complete_finished_parties
        promote_waiting_parties
      end
    end
  
    private
  
    attr_reader :restaurant, :now
  
    def complete_finished_parties
      restaurant.parties
                .in_service
                .where(completes_at: ..now)
                .find_each do |party|
        party.update!(
          status: :completed,
          completed_at: now
        )
      end
    end
  
    def promote_waiting_parties
      return if restaurant.parties.ready.exists?

      party = restaurant.parties.waiting.in_queue_order.first

      return if party.blank?
      return if party.party_size > restaurant.available_seats

      party.update!(
        status: :ready,
        ready_at: now
      )
    end
  end
