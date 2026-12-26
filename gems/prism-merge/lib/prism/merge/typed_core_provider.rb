# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Prism
  module Merge
    # Routes Ruby merge operations through the native Prism parser and the core walk.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.ruby"
      FAMILY = "ruby"
      DIALECTS = [:ruby].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.ruby"
      CORE_PROFILE = "kernel.ruby.statements.v1"
      PACKAGE = "prism-merge"

      def self.available?
        require "structuredmerge_core" unless defined?(::StructuredmergeCore)
        ::StructuredmergeCore.respond_to?(:register_prism_parser)
      rescue LoadError
        false
      end

      private

      def parser_backends = [:rust_prism]
      def parser_backend_available?(backend) = backend == "rust_prism" && self.class.available?
      def register_parser_backend(_dialect, _backend) = core.register_prism_parser.id
      def package_version = Prism::Merge::Version::VERSION
      def additional_fields = [:concurrent_additions]

      def policy(operation, request)
        return super unless request.key?(:concurrent_additions)

        additions = request[:concurrent_additions].to_s
        unless operation == :merge3 && %w[conflict keep_both].include?(additions)
          raise UnsupportedCapabilityError, "concurrent_additions must be conflict or keep_both for merge3"
        end

        core::OperationPolicyMerge3.new(value: core::ThreeWayMergePolicy.new(
          render_policy: "source-preserving", fallback_policy: "none", concurrent_additions: additions, extra: {}
        ))
      end
    end
  end
end
