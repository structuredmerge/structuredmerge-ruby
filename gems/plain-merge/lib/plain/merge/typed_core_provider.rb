# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Plain
  module Merge
    # Routes plain-text merges through the core walk, whose nodes are lines.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.text"
      FAMILY = "text"
      DIALECTS = %i[text].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.text"
      CORE_PROFILE = "kernel.text.lines.v1"
      PACKAGE = "plain-merge"

      private

      def package_version = Plain::Merge::Version::VERSION
      def parser_language(_dialect) = "text"
      def additional_fields = %i[path_name labels conflict_marker_size]

      # Git passes its marker width and labels. A path is context, never a
      # selector, and only a three-way merge renders markers.
      def policy(operation, request)
        return super unless operation == :merge3

        width = request[:conflict_marker_size]
        core::OperationPolicyMerge3.new(value: core::ThreeWayMergePolicy.new(
          render_policy: "source-preserving", fallback_policy: "none",
          conflict_marker_size: width && Integer(width),
          labels: request.fetch(:labels, {}).to_h { |role, label| [role.to_s, label.to_s] },
          extra: {}
        ))
      end
    end
  end
end
