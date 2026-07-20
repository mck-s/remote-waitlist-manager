class PartiesController < ApplicationController
    def new
      @restaurant = Restaurant.first!
      @party = Party.new
      @current_parties = @restaurant.parties.current.in_queue_order
    end
  
    def create
      @restaurant = Restaurant.first!
      @party = JoinWaitlist.new(
        restaurant: @restaurant,
        attributes: party_params
      ).call
  
      if @party.persisted?
        redirect_to party_path(@party.public_token)
      else
        @current_parties = @restaurant.parties.current.in_queue_order
        render :new, status: :unprocessable_entity
      end
    end
  
    def show
      @party = Party.find_by!(public_token: params[:token])
    end
  
    def status
      @party = Party.find_by!(public_token: params[:token])
  
      ReconcileWaitlist.new(
        restaurant: @party.restaurant
      ).call
  
      @party.reload
  
      render partial: "status",
             locals: { party: @party }
    end
  
    def check_in
      @party = Party.find_by!(public_token: params[:token])
  
      CheckInParty.new(
        party: @party
      ).call
  
      redirect_to party_path(@party.public_token)
    rescue CheckInParty::InvalidStatus
      redirect_to party_path(@party.public_token),
                  alert: "Party cannot be checked in."
    end
  
    private
  
    def party_params
      params.expect(
        party: [
          :name,
          :party_size
        ]
      )
    end
  end
