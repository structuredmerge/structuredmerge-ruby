# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Markdown
  module Merge
    # Routes Markdown merge operations through the core walk.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.markdown"
      FAMILY = "markdown"
      DIALECTS = %i[markdown].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.markdown"
      CORE_PROFILE = "kernel.markdown.sections.v1"
      PACKAGE = "markdown-merge"

      private

      def package_version = Markdown::Merge::Version::VERSION
      def parser_language(_dialect) = "markdown"
    end
  end
end
