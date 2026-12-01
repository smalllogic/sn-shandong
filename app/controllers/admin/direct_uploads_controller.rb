class Admin::DirectUploadsController < ActiveStorage::DirectUploadsController
  before_action :authorize_upload

  private

  def authorize_upload
    return head :unauthorized unless user_signed_in?

    head :forbidden unless current_user.admin_role?
  end
end
