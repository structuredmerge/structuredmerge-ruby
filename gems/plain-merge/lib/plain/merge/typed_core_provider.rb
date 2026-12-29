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
    end
  end
end
