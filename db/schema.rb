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

ActiveRecord::Schema[8.1].define(version: 2025_10_23_180007) do
  # These are extensions that must be enabled in order to support this database
  enable_extension "pg_catalog.plpgsql"
  enable_extension "vector"

  create_table "ai_patent_categories", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.boolean "default", default: false
    t.string "name", null: false
    t.bigint "parent_id"
    t.datetime "updated_at", null: false
    t.index ["parent_id"], name: "index_ai_patent_categories_on_parent_id"
  end

  create_table "ai_patent_details", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "field_of_invention"
    t.bigint "parent_category_id"
    t.bigint "patent_id", null: false
    t.string "status", default: "processing", null: false
    t.string "status_message"
    t.bigint "subcategory_id"
    t.string "summary"
    t.jsonb "technical_principles", default: []
    t.datetime "updated_at", null: false
    t.index ["parent_category_id"], name: "index_ai_patent_details_on_parent_category_id"
    t.index ["patent_id"], name: "index_ai_patent_details_on_patent_id", unique: true
    t.index ["subcategory_id"], name: "index_ai_patent_details_on_subcategory_id"
    t.index ["technical_principles"], name: "index_ai_patent_details_on_technical_principles", using: :gin
  end

  create_table "independent_claims", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.integer "number"
    t.bigint "patent_detail_id"
    t.bigint "patent_id", null: false
    t.text "text"
    t.datetime "updated_at", null: false
    t.integer "word_count"
    t.index ["patent_detail_id"], name: "index_independent_claims_on_patent_detail_id"
    t.index ["patent_id"], name: "index_independent_claims_on_patent_id"
  end

  create_table "patent_details", force: :cascade do |t|
    t.text "abstract"
    t.datetime "created_at", null: false
    t.jsonb "current_assignees", default: []
    t.string "data_source"
    t.text "description"
    t.string "external_id"
    t.date "filling_date"
    t.bigint "patent_id", null: false
    t.date "priority_date"
    t.date "publication_date"
    t.string "title"
    t.datetime "updated_at", null: false
    t.index ["patent_id"], name: "index_patent_details_on_patent_id"
  end

  create_table "patents", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "external_id", null: false
    t.datetime "updated_at", null: false
    t.index ["external_id"], name: "index_patents_on_external_id", unique: true
  end

  create_table "technical_principles", force: :cascade do |t|
    t.bigint "ai_patent_detail_id", null: false
    t.datetime "created_at", null: false
    t.vector "embedding", limit: 1536
    t.string "principle_text", null: false
    t.datetime "updated_at", null: false
    t.index ["ai_patent_detail_id"], name: "index_technical_principles_on_ai_patent_detail_id"
    t.index ["embedding"], name: "index_technical_principles_on_embedding", opclass: :vector_cosine_ops, using: :hnsw
  end

  create_table "users", force: :cascade do |t|
    t.datetime "created_at", null: false
    t.string "email", null: false
    t.string "first_name"
    t.string "last_name"
    t.string "password_digest"
    t.boolean "super_admin", default: false
    t.datetime "updated_at", null: false
    t.index ["email"], name: "index_users_on_email", unique: true
  end

  add_foreign_key "ai_patent_categories", "ai_patent_categories", column: "parent_id"
  add_foreign_key "ai_patent_details", "ai_patent_categories", column: "parent_category_id"
  add_foreign_key "ai_patent_details", "ai_patent_categories", column: "subcategory_id"
  add_foreign_key "ai_patent_details", "patents"
  add_foreign_key "independent_claims", "patent_details"
  add_foreign_key "independent_claims", "patents"
  add_foreign_key "patent_details", "patents"
  add_foreign_key "technical_principles", "ai_patent_details"
end
