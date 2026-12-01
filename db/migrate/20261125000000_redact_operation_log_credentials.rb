class RedactOperationLogCredentials < ActiveRecord::Migration[8.1]
  class AuditEntry < ActiveRecord::Base
    self.table_name = "operation_logs"
  end

  def up
    filter = ActiveSupport::ParameterFilter.new(%i[passw token secret])

    AuditEntry.where.not(details: nil).find_each do |entry|
      details = parse_details(entry.details)
      next unless details.is_a?(Hash) && details["params"].is_a?(Hash)

      filtered = filter.filter(details["params"])
      next if filtered == details["params"]

      entry.update_columns(details: details.merge("params" => filtered).to_json)
    end
  end

  def down
    raise ActiveRecord::IrreversibleMigration, "Redacted credentials cannot be restored"
  end

  private

  def parse_details(value)
    JSON.parse(value)
  rescue JSON::ParserError
    nil
  end
end
