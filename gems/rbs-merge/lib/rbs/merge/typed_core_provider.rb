# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Rbs
  module Merge
    # Runs core's RBS merge profile with its tree-sitter RBS parser.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.rbs"
      FAMILY = "rbs"
      DIALECTS = %i[rbs].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.rbs"
      CORE_PROFILE = "kernel.rbs.declarations.v1"
      PACKAGE = "rbs-merge"
      MERGE3_FIELDS = %i[concurrent_additions conflict_resolution labels conflict_marker_size].freeze

      private

      def package_version = Rbs::Merge::Version::VERSION
      def parser_language(_dialect) = "rbs"
      def additional_fields = [*MERGE3_FIELDS, :add_template_only_items]

      def policy(operation, request)
        options = request.slice(*MERGE3_FIELDS).compact
        return super if options.empty?
        raise UnsupportedCapabilityError, "#{options.keys.join(", ")} cannot be applied to #{operation}" unless operation == :merge3

        missing = options.keys.reject { |field| core::ThreeWayMergePolicy.method_defined?(field) }
        raise UnsupportedCapabilityError, "This core build cannot apply #{missing.join(", ")}" unless missing.empty?

        three_way_policy(options)
      end

      def three_way_policy(options)
        if options.key?(:concurrent_additions)
          options[:concurrent_additions] = options[:concurrent_additions].to_s
          unless %w[conflict keep_both].include?(options[:concurrent_additions])
            raise UnsupportedCapabilityError, "concurrent_additions must be conflict or keep_both"
          end
        end
        options[:conflict_resolution] = options[:conflict_resolution].to_s if options.key?(:conflict_resolution)
        options[:labels] = options[:labels].to_h { |role, label| [role.to_s, label] } if options.key?(:labels)
        # Git passes the marker width as text.
        options[:conflict_marker_size] = Integer(options[:conflict_marker_size]) if options.key?(:conflict_marker_size)
        core::OperationPolicyMerge3.new(value: core::ThreeWayMergePolicy.new(
          render_policy: "source-preserving", fallback_policy: "none", **options, extra: {}
        ))
      end
    end
  end
end
