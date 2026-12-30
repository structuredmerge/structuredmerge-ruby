# frozen_string_literal: true

require "ast/merge/typed_core_provider"

module Yaml
  module Merge
    # Routes YAML merges through the core walk, which reads tree-sitter YAML.
    class TypedCoreProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.yaml"
      FAMILY = "yaml"
      DIALECTS = %i[yaml].freeze
      OPERATIONS = %i[merge2 merge3].freeze
      CORE_PROVIDER = "kernel.yaml.document"
      CORE_PROFILE = "kernel.yaml.document.v1"
      PACKAGE = "yaml-merge"

      private

      def package_version = Yaml::Merge::Version::VERSION
      def parser_language(_dialect) = "yaml"
      def additional_fields = [*super, :preference, :add_template_only_nodes]
    end
  end
end
