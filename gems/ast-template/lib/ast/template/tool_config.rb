# frozen_string_literal: true

require "date"
require "yaml"

module Ast
  module Template
    # Per-tool YAML config files for templating tools (kettle-jem, kettle-fwd, ...).
    #
    # Each tool owns one canonical path (e.g. ".structuredmerge/kettle-jem.yml")
    # and may still read legacy paths (e.g. ".kettle-jem.yml"). Having both the
    # canonical file and a legacy file is an error, because the legacy file
    # would be silently ignored.
    #
    # Tool-specific schema checks stay with the tool: pass them as a block to
    # {.load}. This module only enforces that the root is a mapping.
    module ToolConfig
      # Raised for unreadable or invalid config when no error_class is given.
      class Error < StandardError; end

      DEFAULT_PERMITTED_CLASSES = [Date].freeze

      module_function

      # Resolve which config file a project uses.
      #
      # @param project_root [String] project directory
      # @param canonical [String] canonical path, relative to project_root
      # @param legacy [Array<String>, String] legacy paths, relative to project_root,
      #   in priority order
      # @param tool [String] tool name used in error messages
      # @param error_class [Class] exception class to raise
      # @return [String] absolute path of the canonical file when it exists, else
      #   the first existing legacy file, else the canonical path (which may not exist)
      # @raise [error_class] when the canonical file and a legacy file both exist
      def path(project_root, canonical:, tool:, legacy: [], error_class: Error, **_options)
        canonical_path = File.join(project_root, canonical)
        legacy_rels = Array(legacy)
        existing_legacy = legacy_rels.find { |rel| File.exist?(File.join(project_root, rel)) }

        if File.exist?(canonical_path) && existing_legacy
          raise error_class, "Invalid #{tool} config: both #{canonical} and legacy #{existing_legacy} exist in #{project_root}. " \
            "The legacy file is silently ignored when both are present, so this combination is not supported. " \
            "Merge any unique settings from #{existing_legacy} into #{canonical}, then delete #{existing_legacy}."
        end
        return canonical_path if File.exist?(canonical_path)
        return File.join(project_root, existing_legacy) if existing_legacy

        canonical_path
      end

      # Path of the resolved config file relative to project_root.
      #
      # @return [String]
      def relative_path(project_root, **options)
        File.expand_path(path(project_root, **options)).delete_prefix("#{File.expand_path(project_root.to_s)}/")
      end

      # Load and validate a tool config.
      #
      # @param project_root [String] project directory
      # @param permitted_classes [Array<Class>] extra classes allowed in YAML
      # @param options [Hash] canonical:, legacy:, tool:, error_class: (see {.path})
      # @yieldparam config [Hash] parsed config, for tool-specific validation
      # @return [Hash] parsed config; {} when no config file exists
      # @raise [error_class] on YAML syntax errors or a non-mapping root
      def load(project_root, permitted_classes: DEFAULT_PERMITTED_CLASSES, **options)
        error_class = options.fetch(:error_class, Error)
        tool = options.fetch(:tool)
        config_path = path(project_root, **options)
        return {} unless File.exist?(config_path)

        begin
          config = YAML.safe_load_file(config_path, permitted_classes: permitted_classes, aliases: false) || {}
        rescue Psych::SyntaxError => error
          raise error_class, "Invalid #{relative_path(project_root, **options)}: #{error.message}"
        end
        raise error_class, "Invalid #{tool} config: root must be a mapping" unless config.is_a?(Hash)

        yield config if block_given?
        config
      end
    end
  end
end
