require "test_helper"

class PartyTest < ActiveSupport::TestCase
  setup do
    @restaurant = Restaurant.create!
  end

  test "creates a waiting party with a token and joined time" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4
    )

    assert party.waiting?
    assert party.public_token.present?
    assert party.joined_at.present?
  end

  test "normalizes surrounding whitespace from name" do
    party = @restaurant.parties.create!(
      name: "  Alice  ",
      party_size: 4
    )

    assert_equal "Alice", party.name
  end

  test "requires a name" do
    party = @restaurant.parties.new(
      name: "",
      party_size: 4
    )

    assert_not party.valid?
    assert_includes party.errors[:name], "can't be blank"
  end

  test "requires party size to be between one and capacity" do
    too_small = @restaurant.parties.new(name: "Small", party_size: 0)
    too_large = @restaurant.parties.new(name: "Large", party_size: 11)

    assert_not too_small.valid?
    assert_not too_large.valid?
  end

  test "calculates service duration as three seconds per person" do
    party = @restaurant.parties.new(
      name: "Alice",
      party_size: 4
    )

    assert_equal 12.seconds, party.service_duration
  end

  test "orders queued parties by joined time and id" do
    joined_at = Time.current

    first = @restaurant.parties.create!(
      name: "First",
      party_size: 2,
      joined_at:
    )

    second = @restaurant.parties.create!(
      name: "Second",
      party_size: 2,
      joined_at:
    )

    assert_equal [first, second], @restaurant.parties.in_queue_order.to_a
  end
end