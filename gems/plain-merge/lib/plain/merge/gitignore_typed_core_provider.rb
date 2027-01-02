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

      def self.structural_deletion_available?
        available? && ::StructuredmergeCore.respond_to?(:execute_structural_edits) &&
          TreeHaver::Backends::RustTslp.respond_to?(:register_cached_language_parser)
      end

      # Match only parser-confirmed patterns. The block owns any caller policy
      # for interpreting their text. CRISPR deletes the exact profile keys.
      def delete_patterns(source)
        backend = TreeHaver::Backends::RustTslp
        parser = backend::Parser.new
        parser.language = backend::Language.new(:gitignore)
        tree = parser.parse(source)
        parsed = tree.inner_tree.parsed
        raise TreeHaver::Error, "Gitignore parser rejected the source" unless parsed.ok

        keys = tree.root_node.children.filter_map do |node|
          next unless node.type == "pattern"

          pattern = node.text
          "gitignore:#{pattern}" if yield(pattern)
        end.uniq
        return source if keys.empty?

        backend.register_cached_language_parser(:gitignore)
        apply_pattern_deletes(tree, keys)
      end

      private

      def apply_pattern_deletes(tree, keys)
        source = core::SourceInput.new(descriptor: tree.inner_tree.parsed.source, bytes: tree.source.bytes)
        edit = core::StructuralEdit.new(action: "delete", keys: keys,
          limit: core::StructuralMatchLimit.new(constraints: []))
        request = core::StructuralEditRequest.new(request_id: "ruby-gitignore-delete",
          profile_id: CORE_PROFILE, source: source, operations: [edit])
        max_bytes = 64 * 1024 * 1024
        max_nodes = 1_000_000
        limits = core::StructuralEditLimits.new(
          source_edits: core::SourceEditLimits.new(max_input_bytes: max_bytes, max_output_bytes: max_bytes, max_edits: max_nodes),
          parse: core::ParseLimits.new(max_batch_items: 1, max_input_bytes: max_bytes, max_nodes: max_nodes, max_diagnostics: 1000),
          max_operations: 1, max_selectors: max_nodes, max_selector_bytes: max_bytes
        )
        core.execute_structural_edits(request, limits).output
      end

      def package_version = Plain::Merge::Version::VERSION
      def parser_language(_dialect) = "gitignore"
    end
  end
end
