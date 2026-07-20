require "test_helper"

class JoinWaitlistTest < ActiveSupport::TestCase
  setup do
    @restaurant = Restaurant.create!
    @now = Time.zone.parse("2026-07-20 12:00:00")
  end

  test "creates and reconciles a valid party" do
    party = JoinWaitlist.new(
      restaurant: @restaurant,
      attributes: {
        name: "Alice",
        party_size: 4
      },
      now: @now
    ).call

    assert party.persisted?
    assert party.ready?
    assert_equal "Alice", party.name
    assert_equal 4, party.party_size
    assert_equal @now, party.ready_at
  end

  test "returns an invalid unsaved party" do
    party = JoinWaitlist.new(
      restaurant: @restaurant,
      attributes: {
        name: "",
        party_size: 0
      },
      now: @now
    ).call

    assert_not party.persisted?
    assert party.invalid?
    assert party.errors[:name].any?
    assert party.errors[:party_size].any?
  end

  test "preserves FIFO when the first waiting party cannot fit" do
    @restaurant.parties.create!(
      name: "Dining",
      party_size: 6,
      status: :in_service,
      checked_in_at: @now,
      completes_at: @now + 30.seconds
    )

    first = JoinWaitlist.new(
      restaurant: @restaurant,
      attributes: {
        name: "First",
        party_size: 5
      },
      now: @now
    ).call

    second = JoinWaitlist.new(
      restaurant: @restaurant,
      attributes: {
        name: "Second",
        party_size: 2
      },
      now: @now + 1.second
    ).call

    assert first.waiting?
    assert second.waiting?
  end
end