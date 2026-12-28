# frozen_string_literal: true

require "ast/merge"
require "ast/merge/typed_core_provider"

module Go
  module Merge
    # Opt-in typed Go function profile. Compatibility name, not a prototype dependency.
    class RustHostProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.go"
      FAMILY = "go"
      DIALECTS = [:go].freeze
      OPERATIONS = %i[analyze diff2 merge2 merge3].freeze
      CORE_PROVIDER = "kernel.go"
      CORE_PROFILE = "kernel.go.owners.v1"
      PACKAGE = "go-merge"

      def capabilities
        super.merge(ast_ownership: :top_level_functions).freeze
      end

      private

      def package_version = Go::Merge::Version::VERSION
      def parser_language(dialect) = dialect
      def owner_path(owner) = owner.fetch("id")

      def additional_fields = %i[path_name labels conflict_marker_size]

      def merge3_policy(request)
        width = request[:conflict_marker_size]
        width = Integer(width, 10) if width.is_a?(String) # Git argv is textual.
        core::ThreeWayMergePolicy.new(render_policy: "source-preserving", fallback_policy: "none",
          labels: request.fetch(:labels, {}).transform_keys(&:to_s), conflict_marker_size: width, extra: {})
      end

      def policy(operation, request)
        return super unless operation == :merge3

        core::OperationPolicyMerge3.new(value: merge3_policy(request))
      end
    end
  end
end
