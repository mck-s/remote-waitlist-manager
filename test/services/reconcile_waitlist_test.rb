require "test_helper"

class ReconcileWaitlistTest < ActiveSupport::TestCase
  setup do
    @restaurant = Restaurant.create!
    @now = Time.zone.parse("2026-07-20 12:00:00")
  end

  test "marks finished in-service parties as completed" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :in_service,
      checked_in_at: @now - 20.seconds,
      completes_at: @now - 8.seconds
    )

    ReconcileWaitlist.new(
      restaurant: @restaurant,
      now: @now
    ).call

    party.reload

    assert party.completed?
    assert_equal @now, party.completed_at
  end

  test "does not complete an in-service party before its completion time" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :in_service,
      checked_in_at: @now,
      completes_at: @now + 12.seconds
    )

    ReconcileWaitlist.new(
      restaurant: @restaurant,
      now: @now
    ).call

    assert party.reload.in_service?
  end

  test "promotes the first waiting party when capacity is available" do
    first = @restaurant.parties.create!(
      name: "First",
      party_size: 4,
      joined_at: @now - 2.minutes
    )

    second = @restaurant.parties.create!(
      name: "Second",
      party_size: 6,
      joined_at: @now - 1.minute
    )

    ReconcileWaitlist.new(
      restaurant: @restaurant,
      now: @now
    ).call

    assert first.reload.ready?
    assert second.reload.waiting?
    assert_equal @now, first.ready_at
  end

  test "does not promote another party while one is already ready" do
    @restaurant.parties.create!(
      name: "Ready",
      party_size: 4,
      status: :ready,
      ready_at: @now - 1.minute
    )

    waiting = @restaurant.parties.create!(
      name: "Waiting",
      party_size: 4,
      joined_at: @now - 30.seconds
    )

    ReconcileWaitlist.new(
      restaurant: @restaurant,
      now: @now
    ).call

    assert waiting.reload.waiting?
  end

  test "preserves strict FIFO and does not skip a party that cannot fit" do
    @restaurant.parties.create!(
      name: "Already seated",
      party_size: 4,
      status: :in_service,
      checked_in_at: @now,
      completes_at: @now + 12.seconds
    )

    first = @restaurant.parties.create!(
      name: "First",
      party_size: 7,
      joined_at: @now - 2.minutes
    )

    second = @restaurant.parties.create!(
      name: "Second",
      party_size: 2,
      joined_at: @now - 1.minute
    )

    ReconcileWaitlist.new(
      restaurant: @restaurant,
      now: @now
    ).call

    assert first.reload.waiting?
    assert second.reload.waiting?
  end

  test "completed parties release capacity for waiting parties" do
    finishing = @restaurant.parties.create!(
      name: "Finishing",
      party_size: 8,
      status: :in_service,
      checked_in_at: @now - 30.seconds,
      completes_at: @now - 6.seconds
    )

    waiting = @restaurant.parties.create!(
      name: "Waiting",
      party_size: 8,
      joined_at: @now - 1.minute
    )

    ReconcileWaitlist.new(
      restaurant: @restaurant,
      now: @now
    ).call

    assert finishing.reload.completed?
    assert waiting.reload.ready?
  end
end
