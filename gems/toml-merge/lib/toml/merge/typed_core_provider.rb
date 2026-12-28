# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Toml
  module Merge
    # Routes TOML merge operations through the core walk.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.toml"
      FAMILY = "toml"
      DIALECTS = %i[toml].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.toml"
      CORE_PROFILE = "kernel.toml.document.v1"
      PACKAGE = "toml-merge"

      private

      def package_version = Toml::Merge::Version::VERSION
      def parser_language(_dialect) = "toml"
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
