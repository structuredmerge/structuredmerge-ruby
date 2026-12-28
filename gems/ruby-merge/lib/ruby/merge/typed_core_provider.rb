# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Ruby
  module Merge
    # Runs the Ruby merge profiles with core's tree-sitter Ruby parser.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.ruby.tslp"
      FAMILY = "ruby"
      DIALECTS = %i[ruby gemfile].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.ruby"
      CORE_PROFILE = "kernel.ruby.statements.v1"
      PACKAGE = "ruby-merge"

      private

      def package_version = Ruby::Merge::Version::VERSION
      def parser_language(_dialect) = "ruby"
    end
  end
end
