# frozen_string_literal: true

require "test_helper"

class Api::V1::ApiCacheTest < ActionDispatch::IntegrationTest
  setup do
    @original_cache = Rails.cache
    @original_env_present = ENV.key?("API_CACHE")
    @original_env_value = ENV["API_CACHE"]

    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    ENV["API_CACHE"] = "true"

    @project = Project.create!(name: "Cached Project", description: "Initial")
    @prompt = Prompt.create!(project: @project, title: "Cached Prompt", body: "# Hello", pinned: true, pinned_position: 1)
  end

  teardown do
    Rails.cache = @original_cache
    if @original_env_present
      ENV["API_CACHE"] = @original_env_value
    else
      ENV.delete("API_CACHE")
    end
  end

  test "caches all six DB-backed GET endpoints and returns HIT on repeat requests" do
    endpoints = [
      api_v1_projects_url,
      api_v1_project_url(@project),
      api_v1_prompts_url,
      api_v1_prompt_url(@prompt),
      api_v1_stats_url,
      attachments_api_v1_prompt_url(@prompt)
    ]

    endpoints.each do |url|
      get url, as: :json
      assert_response :success
      assert_equal "MISS", response.headers["X-Api-Cache"], "Expected MISS for first GET #{url}"
      first_body = response.body

      get url, as: :json
      assert_response :success
      assert_equal "HIT", response.headers["X-Api-Cache"], "Expected HIT for second GET #{url}"
      assert_equal first_body, response.body
    end
  end

  test "invalidates cache when project or prompt is updated via model or API" do
    get api_v1_projects_url, as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]

    get api_v1_projects_url, as: :json
    assert_equal "HIT", response.headers["X-Api-Cache"]

    @project.update!(name: "Renamed Project")

    get api_v1_projects_url, as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]
    assert_includes response.body, "Renamed Project"
  end

  test "invalidates cache on reorder_pinned" do
    second = Prompt.create!(title: "Second Pinned", body: "Body", pinned: true, pinned_position: 2)

    get api_v1_prompts_url, params: { pinned: "true" }, as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]

    get api_v1_prompts_url, params: { pinned: "true" }, as: :json
    assert_equal "HIT", response.headers["X-Api-Cache"]

    patch reorder_pinned_api_v1_prompts_url, params: { prompt_ids: [ second.id, @prompt.id ] }, as: :json
    assert_response :success

    get api_v1_prompts_url, params: { pinned: "true" }, as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]
    ids = JSON.parse(response.body)["prompts"].map { |p| p["id"] }
    assert_equal [ second.id, @prompt.id ], ids
  end

  test "invalidates cache when attachment is added or purged" do
    get attachments_api_v1_prompt_url(@prompt), as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]

    get attachments_api_v1_prompt_url(@prompt), as: :json
    assert_equal "HIT", response.headers["X-Api-Cache"]

    file = Rack::Test::UploadedFile.new(StringIO.new("hello"), "text/plain", original_filename: "note.txt")
    post attachments_api_v1_prompt_url(@prompt), params: { files: [ file ] }
    assert_response :created

    get attachments_api_v1_prompt_url(@prompt), as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]
    assert_equal 1, JSON.parse(response.body)["attachments"].size

    attachment_id = JSON.parse(response.body)["attachments"].first["id"]
    delete "/api/v1/prompts/#{@prompt.id}/attachments/#{attachment_id}", as: :json
    assert_response :success

    get attachments_api_v1_prompt_url(@prompt), as: :json
    assert_equal "MISS", response.headers["X-Api-Cache"]
    assert_equal 0, JSON.parse(response.body)["attachments"].size
  end

  test "bypasses cache when API_CACHE is false" do
    ENV["API_CACHE"] = "false"

    get api_v1_stats_url, as: :json
    assert_response :success
    assert_equal "BYPASS", response.headers["X-Api-Cache"]

    get api_v1_stats_url, as: :json
    assert_response :success
    assert_equal "BYPASS", response.headers["X-Api-Cache"]
  end
end
