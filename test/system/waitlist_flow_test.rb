require "application_system_test_case"

class WaitlistFlowTest < ApplicationSystemTestCase
  setup do
    Party.delete_all
    Restaurant.delete_all

    @restaurant = Restaurant.create!
  end

  test "customer joins the waitlist and checks in" do
    visit root_path

    fill_in "Your name", with: "Alice"
    fill_in "Party size", with: 2

    click_button "Join waitlist"

    assert_current_path %r{/parties/}

    assert_text "Alice"
    assert_text "Party size: 2"

    assert_text "Your table is ready!", wait: 5

    click_button "Check in"

    assert_text "In service", wait: 5
    assert_text "You are checked in and currently being seated."
  end
end