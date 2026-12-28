# frozen_string_literal: true

require "ruby/merge/typed_core_provider"

module Prism
  module Merge
    # Routes Ruby merge operations through the native Prism parser and the core walk.
    class TypedCoreProvider < Ruby::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.ruby"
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
    end
  end
end
