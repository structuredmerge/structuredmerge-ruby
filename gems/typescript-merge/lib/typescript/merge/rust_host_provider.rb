# frozen_string_literal: true

require "ast/merge"
require "ast/merge/typed_core_provider"

module TypeScript
  module Merge
    # Opt-in typed TypeScript/TSX declaration profile. Compatibility name, not a prototype dependency.
    class RustHostProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.typescript"
      FAMILY = "typescript"
      DIALECTS = %i[typescript tsx].freeze
      OPERATIONS = %i[analyze diff2 merge2 merge3].freeze
      CORE_PROVIDER = "kernel.typescript"
      CORE_PROFILE = "kernel.typescript.owners.v1"
      PACKAGE = "typescript-merge"

      def capabilities
        super.merge(ast_ownership: :top_level_declarations).freeze
      end

      private

      def parser_backends = %i[rust_tslp typescript_oxc]

      def parser_backend_available?(backend)
        return super unless backend == "typescript_oxc"

        require "structuredmerge_core" unless defined?(::StructuredmergeCore)
        ::StructuredmergeCore.respond_to?(:register_typescript_oxc_parser)
      rescue LoadError
        false
      end

      def register_parser_backend(dialect, backend)
        return super unless backend == "typescript_oxc"

        core.register_typescript_oxc_parser("typescript.oxc.ruby").id
      end

      def package_version = TypeScript::Merge::Version::VERSION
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
