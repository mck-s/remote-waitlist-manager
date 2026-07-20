class CreateParties < ActiveRecord::Migration[8.1]
  def change
    create_table :parties do |t|
      t.references :restaurant, null: false, foreign_key: true

      t.string :public_token, null: false
      t.string :name, null: false
      t.integer :party_size, null: false
      t.integer :status, null: false, default: 0
      t.datetime :joined_at, null: false
      t.datetime :ready_at
      t.datetime :checked_in_at
      t.datetime :completes_at
      t.datetime :completed_at

      t.timestamps
    end

    add_index :parties, :public_token, unique: true

    add_index :parties,
              %i[restaurant_id status joined_at id],
              name: "index_parties_on_restaurant_queue"

    add_index :parties,
              %i[restaurant_id status completes_at],
              name: "index_parties_on_restaurant_completion"

    add_check_constraint :parties,
                         "party_size BETWEEN 1 AND 10",
                         name: "parties_party_size_range"
  end
end