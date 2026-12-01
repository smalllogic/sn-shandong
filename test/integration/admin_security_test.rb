require "test_helper"
require_relative "../../db/migrate/20261125000000_redact_operation_log_credentials"

class AdminSecurityTest < ActionDispatch::IntegrationTest
  test "guests and customers cannot create direct upload blobs" do
    assert_no_difference("ActiveStorage::Blob.count") do
      post rails_direct_uploads_path, params: direct_upload_params, as: :json
      assert_response :unauthorized

      sign_in users(:two)
      post rails_direct_uploads_path, params: direct_upload_params, as: :json
      assert_response :forbidden
    end
  end

  test "an editor can request a direct upload for rich text" do
    editor = User.create!(email: "upload-editor@example.com", password: "editor-password", role: "editor")
    sign_in editor

    assert_difference("ActiveStorage::Blob.count", 1) do
      post rails_direct_uploads_path, params: direct_upload_params, as: :json
      assert_response :success
      assert response.parsed_body.dig("direct_upload", "url").present?
    end
  end

  test "admin password changes write audit metadata without passwords or tokens" do
    admin = users(:one)
    new_password = "new-password-for-audit-test"
    sign_in admin

    assert_difference("OperationLog.count", 1) do
      patch admin_profile_path, params: {
        user: { current_password: "password123", password: new_password, password_confirmation: new_password },
        authenticity_token: "test-request-token"
      }
      assert_redirected_to edit_admin_profile_path
    end

    assert admin.reload.valid_password?(new_password)
    details = JSON.parse(admin.operation_logs.find_by!(action: "profiles#update").details)
    assert_equal admin_profile_path, details.fetch("path")
    assert_equal "[FILTERED]", details.dig("params", "user", "current_password")
    assert_equal "[FILTERED]", details.dig("params", "user", "password")
    assert_equal "[FILTERED]", details.dig("params", "authenticity_token")
  end

  test "the migration redacts legacy credentials without deleting the audit event" do
    entry = users(:one).operation_logs.create!(
      action: "profiles#update",
      details: {
        path: admin_profile_path,
        params: { user: { current_password: "legacy-test-password" }, authenticity_token: "legacy-test-token" }
      }.to_json
    )

    assert_no_difference("OperationLog.count") { RedactOperationLogCredentials.new.up }
    details = JSON.parse(entry.reload.details)
    assert_equal admin_profile_path, details["path"]
    assert_equal "[FILTERED]", details.dig("params", "user", "current_password")
    assert_equal "[FILTERED]", details.dig("params", "authenticity_token")
  end

  private

  def direct_upload_params
    content = "test image upload"
    {
      blob: {
        filename: "catalog.png",
        byte_size: content.bytesize,
        checksum: Digest::MD5.base64digest(content),
        content_type: "image/png"
      }
    }
  end
end
