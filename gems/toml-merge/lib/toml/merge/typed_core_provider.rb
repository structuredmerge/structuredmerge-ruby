# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Toml
  module Merge
    # Routes TOML merge operations through the core walk.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.toml"
      FAMILY = "toml"
      DIALECTS = %i[toml].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.toml"
      CORE_PROFILE = "kernel.toml.document.v1"
      PACKAGE = "toml-merge"

      private

      def package_version = Toml::Merge::Version::VERSION
      def parser_language(_dialect) = "toml"
    end
  end
end
