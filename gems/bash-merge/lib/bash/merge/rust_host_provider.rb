# frozen_string_literal: true

require "ast/merge"
require "ast/merge/typed_core_provider"

module Bash
  module Merge
    # Opt-in Rust provider for the portable top-level function/assignment and
    # literal-title test-harness subset. Compatibility name, not a prototype dependency.
    class RustHostProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.bash"
      FAMILY = "bash"
      DIALECTS = [:bash].freeze
      OPERATIONS = %i[analyze diff2 merge2 merge3].freeze
      CORE_PROVIDER = "kernel.bash"
      CORE_PROFILE = "kernel.bash.owners.v1"
      PACKAGE = "bash-merge"

      def capabilities
        super.merge(ast_ownership: :top_level_functions_assignments_and_literal_test_titles).freeze
      end

      private

      def package_version = Bash::Merge::Version::VERSION
      def parser_language(dialect) = dialect
      def owner_path(owner) = owner.fetch("id")

      def additional_fields = %i[path_name labels conflict_marker_size]

      # Git passes its marker width and labels. A path is context, never a
      # language selector, and only a three-way merge renders markers.
      def policy(operation, request)
        return super unless operation == :merge3

        width = request[:conflict_marker_size]
        labels = request.fetch(:labels, {})
        core::OperationPolicyMerge3.new(value: core::ThreeWayMergePolicy.new(
          render_policy: "source-preserving", fallback_policy: "none",
          conflict_marker_size: width && Integer(width), labels: labels.to_h { |role, label| [role.to_s, label.to_s] },
          extra: {}
        ))
      end
    end
  end
end
