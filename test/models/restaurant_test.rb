require "test_helper"

class RestaurantTest < ActiveSupport::TestCase
  test "capacity is ten" do
    assert_equal 10, Restaurant::CAPACITY
  end

  test "occupied seats counts only in-service parties" do
    restaurant = Restaurant.create!

    restaurant.parties.create!(
      name: "Waiting",
      party_size: 2
    )

    restaurant.parties.create!(
      name: "Ready",
      party_size: 3,
      status: :ready,
      ready_at: Time.current
    )

    restaurant.parties.create!(
      name: "Dining",
      party_size: 4,
      status: :in_service,
      checked_in_at: Time.current,
      completes_at: 12.seconds.from_now
    )

    restaurant.parties.create!(
      name: "Completed",
      party_size: 1,
      status: :completed,
      completed_at: Time.current
    )

    assert_equal 4, restaurant.occupied_seats
    assert_equal 6, restaurant.available_seats
  end
end
