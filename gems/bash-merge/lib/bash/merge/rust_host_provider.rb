# frozen_string_literal: true

require "ast/merge"
require "ast/merge/typed_core_provider"

module Bash
  module Merge
    # Opt-in Rust provider for the portable top-level function/assignment and
    # literal-title test-harness subset. Compatibility name, not a prototype dependency.
    class RustHostProvider < Ast::Merge::TypedCoreProvider
      PROVIDER_ID = "rust.bash"
      FAMILY = "bash"
      DIALECTS = [:bash].freeze
      OPERATIONS = %i[analyze diff2 merge2 merge3].freeze
      CORE_PROVIDER = "kernel.bash"
      CORE_PROFILE = "kernel.bash.owners.v1"
      PACKAGE = "bash-merge"

      def capabilities
        super.merge(ast_ownership: :top_level_functions_assignments_and_literal_test_titles).freeze
      end

      private

      def package_version = Bash::Merge::Version::VERSION
      def parser_language(dialect) = dialect
      def owner_path(owner) = owner.fetch("id")
    end
  end
end
