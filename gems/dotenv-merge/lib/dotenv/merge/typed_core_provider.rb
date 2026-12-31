# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Dotenv
  module Merge
    # Routes `.env` merges through core's built-in dotenv reader and recursive walk.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.dotenv"
      FAMILY = "dotenv"
      DIALECTS = %i[dotenv].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.dotenv"
      CORE_PROFILE = "kernel.dotenv.document.v1"
      PACKAGE = "dotenv-merge"

      private

      def package_version = Dotenv::Merge::Version::VERSION
      def parser_language(_dialect) = "dotenv"
    end
  end
end
