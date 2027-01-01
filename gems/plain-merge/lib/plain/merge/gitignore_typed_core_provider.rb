# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Plain
  module Merge
    # Routes .gitignore / .aiignore merges through the core walk over TSLP's gitignore grammar.
    class GitignoreTypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.gitignore"
      FAMILY = "gitignore"
      DIALECTS = %i[gitignore].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.gitignore"
      CORE_PROFILE = "kernel.gitignore.document.v1"
      PACKAGE = "plain-merge"

      private

      def package_version = Plain::Merge::Version::VERSION
      def parser_language(_dialect) = "gitignore"
    end
  end
end
