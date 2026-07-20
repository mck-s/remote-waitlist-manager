# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[8.1].define(version: 2026_07_20_070812) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"

  create_table "parties", force: :cascade do |t|
    t.datetime "checked_in_at"
    t.datetime "completed_at"
    t.datetime "completes_at"
    t.datetime "created_at", null: false
    t.datetime "joined_at", null: false
    t.string "name", null: false
    t.integer "party_size", null: false
    t.string "public_token", null: false
    t.datetime "ready_at"
    t.bigint "restaurant_id", null: false
    t.integer "status", default: 0, null: false
    t.datetime "updated_at", null: false
    t.index ["public_token"], name: "index_parties_on_public_token", unique: true
    t.index ["restaurant_id", "status", "completes_at"], name: "index_parties_on_restaurant_completion"
    t.index ["restaurant_id", "status", "joined_at", "id"], name: "index_parties_on_restaurant_queue"
    t.index ["restaurant_id"], name: "index_parties_on_restaurant_id"
    t.check_constraint "party_size >= 1 AND party_size <= 10", name: "parties_party_size_range"
  end

  create_table "restaurants", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  add_foreign_key "parties", "restaurants"
end
