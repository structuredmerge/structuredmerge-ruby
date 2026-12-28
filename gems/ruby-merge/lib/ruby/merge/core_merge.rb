# frozen_string_literal: true

module Ruby
  module Merge
    # Presents what the core walk returns in the shapes the Ruby-family gems publish.
    module CoreMerge
      module_function

      # The result hash of +merge_ruby+.
      def merge2_result(result, policies:)
        return {ok: true, diagnostics: [], output: result.fetch(:output), policies: policies} if result.fetch(:ok)

        diagnostics = result.fetch(:diagnostics).map do |diagnostic|
          category = diagnostic.fetch(:category).to_s
          category = "destination_parse_error" if category == "parse_error" && source_role(diagnostic) == :current
          category = "unsupported_feature" if category == "unsupported_capability"
          {severity: diagnostic.fetch(:severity).to_s, category: category, message: diagnostic.fetch(:message)}
        end
        {ok: false, diagnostics: diagnostics, policies: []}
      end

      # A core result under the identity of the provider that was asked for it.
      def provider_result(operation, result, identity)
        payload = result.slice(:output, :conflicted_output, :typed_result).compact
        rejected = result.fetch(:diagnostics).find { |diagnostic| diagnostic[:category] == :parse_error }
        payload[:source_role] = source_role(rejected) if rejected && !result.fetch(:ok)
        Ast::Merge::ProviderResult.build(
          operation: operation,
          success: result.fetch(:ok),
          envelope: result.slice(:diagnostics, :changes, :conflicts, :render_report, :verification).merge(identity),
          **payload
        )
      end

      # The input a diagnostic is about.
      def source_role(diagnostic)
        Array(diagnostic.dig(:typed_record, :canonical, :source_refs)).first&.fetch(:role)&.to_sym
      end
    end
  end
end
