# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Ruby
  module Merge
    # Runs the Ruby merge profiles with core's tree-sitter Ruby parser.
    # Prism::Merge::TypedCoreProvider runs the same profiles with Prism.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.ruby.tslp"
      FAMILY = "ruby"
      DIALECTS = %i[ruby gemfile].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.ruby"
      CORE_PROFILE = "kernel.ruby.statements.v1"
      PACKAGE = "ruby-merge"
      MERGE2_FIELDS = %i[preference add_template_only_nodes].freeze
      MERGE3_FIELDS = %i[concurrent_additions conflict_resolution labels conflict_marker_size].freeze

      private

      def package_version = Ruby::Merge::Version::VERSION
      def parser_language(_dialect) = "ruby"
      def additional_fields = [*MERGE2_FIELDS, *MERGE3_FIELDS]

      def policy(operation, request)
        misplaced = request.keys & ((operation == :merge2) ? MERGE3_FIELDS : MERGE2_FIELDS)
        unless misplaced.empty?
          raise UnsupportedCapabilityError, "#{misplaced.join(", ")} cannot be applied to #{operation}"
        end

        options = request.slice(*MERGE2_FIELDS, *MERGE3_FIELDS).compact
        return super if options.empty?

        (operation == :merge2) ? directional_policy(options) : three_way_policy(options)
      end

      def directional_policy(options)
        require_policy_fields(core::DirectionalMergePolicy, options)
        options[:preference] = options[:preference].to_s if options.key?(:preference)
        core::OperationPolicyMerge2.new(value: core::DirectionalMergePolicy.new(
          directional_merge: "template-into-current", render_policy: "source-preserving", **options, extra: {}
        ))
      end

      def three_way_policy(options)
        require_policy_fields(core::ThreeWayMergePolicy, options)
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

      def require_policy_fields(policy, options)
        missing = options.keys.reject { |field| policy.method_defined?(field) }
        return if missing.empty?

        raise UnsupportedCapabilityError, "This core build cannot apply #{missing.join(", ")}"
      end
    end
  end
end
