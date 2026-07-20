require "test_helper"

class CheckInPartyTest < ActiveSupport::TestCase
  setup do
    @restaurant = Restaurant.create!
    @now = Time.zone.parse("2026-07-20 12:00:00")
  end

  test "checks in a ready party" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :ready,
      ready_at: @now - 1.minute
    )

    result = CheckInParty.new(
      party:,
      now: @now
    ).call

    assert_equal party, result
    assert party.reload.in_service?
    assert_equal @now, party.checked_in_at
    assert_equal @now + 12.seconds, party.completes_at
  end

  test "does not check in a waiting party" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4
    )

    error = assert_raises(CheckInParty::InvalidStatus) do
      CheckInParty.new(
        party:,
        now: @now
      ).call
    end

    assert_equal "Party must be ready to check in", error.message
    assert party.reload.waiting?
    assert_nil party.checked_in_at
    assert_nil party.completes_at
  end

  test "does not check in an already checked-in party again" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :in_service,
      ready_at: @now - 2.minutes,
      checked_in_at: @now - 1.minute,
      completes_at: @now + 30.seconds
    )

    assert_raises(CheckInParty::InvalidStatus) do
      CheckInParty.new(
        party:,
        now: @now
      ).call
    end
  end
end