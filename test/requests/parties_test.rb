require "test_helper"

class PartiesTest < ActionDispatch::IntegrationTest
  setup do
    @restaurant = Restaurant.create!
  end

  test "shows the join form" do
    get root_path

    assert_response :success
    assert_select "h1", "Join the waitlist"
    assert_select "form[action='#{parties_path}']"
  end

  test "join page shows current parties with names and party images" do
    @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :ready,
      ready_at: Time.current
    )

    @restaurant.parties.create!(
      name: "Finished",
      party_size: 2,
      status: :completed,
      completed_at: Time.current
    )

    get root_path

    assert_response :success
    assert_select ".current-parties h2", "Current parties (1)"
    assert_select ".current-parties__name", "Alice"
    assert_select ".current-parties__name", text: "Finished", count: 0
    assert_select ".current-parties__image[src*='party']"
  end

  test "creates a party and redirects to its public status page" do
    assert_difference("Party.count", 1) do
      post parties_path, params: {
        party: {
          name: "Alice",
          party_size: 4
        }
      }
    end

    party = Party.order(:created_at).last

    assert_redirected_to party_path(party.public_token)
    assert party.ready?
  end

  test "renders validation errors for invalid party details" do
    assert_no_difference("Party.count") do
      post parties_path, params: {
        party: {
          name: "",
          party_size: 0
        }
      }
    end

    assert_response :unprocessable_entity
    assert_select "h2", "Please correct the following:"
  end

  test "shows a party using its public token" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4
    )

    get party_path(party.public_token)

    assert_response :success
    assert_select "h1", "Alice"
    assert_select "strong", text: "Party size:"
  end

  test "returns the status partial" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4
    )

    get status_party_path(party.public_token)

    assert_response :success
    assert_select "#party-status"
    assert_select "strong", text: "Status:"
  end

  test "status poll promotes waiting party and renders the fresh ready state" do
    now = Time.current

    @restaurant.parties.create!(
      name: "Finishing",
      party_size: 10,
      status: :in_service,
      checked_in_at: now - 40.seconds,
      completes_at: now - 10.seconds
    )

    party = @restaurant.parties.create!(
      name: "Waiting",
      party_size: 10,
      joined_at: now - 1.minute
    )

    get status_party_path(party.public_token)

    assert_response :success
    assert party.reload.ready?
    assert_select "#party-status[hx-trigger='every 2s']"
    assert_select "strong", text: "Status:"
    assert_select "p", text: /Ready/
    assert_select "form[action='#{check_in_party_path(party.public_token)}']"
    assert_select ".current-parties h2", "Current parties (1)"
    assert_select ".current-parties__name", "Waiting"
    assert_select ".current-parties__image[src*='party']"
  end

  test "status poll completes in-service party and stops polling in the same response" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :in_service,
      checked_in_at: Time.current - 20.seconds,
      completes_at: Time.current - 8.seconds
    )

    get status_party_path(party.public_token)

    assert_response :success
    assert party.reload.completed?
    assert_select "#party-status"
    assert_select "#party-status[hx-get]", count: 0
    assert_select "#party-status[hx-trigger]", count: 0
    assert_select "p", text: /Completed/
  end

  test "checks in a ready party" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :ready,
      ready_at: Time.current
    )

    post check_in_party_path(party.public_token)

    assert_redirected_to party_path(party.public_token)
    assert party.reload.in_service?
    assert_not_nil party.checked_in_at
    assert_not_nil party.completes_at
  end

  test "does not check in a waiting party" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4
    )

    post check_in_party_path(party.public_token)

    assert_redirected_to party_path(party.public_token)
    assert_equal "Party cannot be checked in.", flash[:alert]
    assert party.reload.waiting?
  end

  test "returns not found for an invalid public token" do
    get party_path("invalid-token")

    assert_response :not_found
  end

test "active party status includes polling attributes" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :in_service,
      checked_in_at: Time.current,
      completes_at: 30.seconds.from_now
    )
  
    get status_party_path(party.public_token)
  
    assert_response :success
    assert_select "#party-status[hx-get]"
    assert_select "#party-status[hx-trigger='every 2s']"
    assert_select "#party-status[hx-swap='outerHTML']"
  end
  
  test "completed party status does not include polling attributes" do
    party = @restaurant.parties.create!(
      name: "Alice",
      party_size: 4,
      status: :completed,
      completed_at: Time.current
    )
  
    get status_party_path(party.public_token)
  
    assert_response :success
    assert_select "#party-status"
    assert_select "#party-status[hx-get]", count: 0
    assert_select "#party-status[hx-trigger]", count: 0
  end
end
