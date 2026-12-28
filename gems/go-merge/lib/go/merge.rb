# frozen_string_literal: true

require "tree_haver"
require "ast/merge"
require_relative "merge/version"

# rubocop:disable Metrics/ModuleLength -- legacy API and native workflow registration share the public Go::Merge surface
module Go
  # Native Go parsing and source-preserving merge APIs.
  module Merge
    module_function

    PACKAGE_NAME = "go-merge"
    TREE_SITTER_BACKEND = TreeHaver::KREUZBERG_LANGUAGE_PACK_BACKEND
    DESTINATION_PREFERRED_ARRAY_POLICY = {surface: "array", name: "destination_preferred_array"}.freeze
    # The Go grammar needs a package clause, so snippets borrow this one.
    SNIPPET_PACKAGE = "package structuredmergesnippet\n\n"
    UTF8_BOM = "\uFEFF"
    BACKEND_REGISTRY = Struct.new(:registered, :mutex).new(false, Mutex.new)

    autoload :NodeWrapper, "go/merge/node_wrapper"
    autoload :FileAnalysis, "go/merge/file_analysis"
    autoload :Provider, "go/merge/provider"
    autoload :RustHostProvider, "go/merge/rust_host_provider"

    def register_backend!
      BACKEND_REGISTRY.mutex.synchronize do
        return if BACKEND_REGISTRY.registered

        TreeHaver::BackendRegistry.register(TREE_SITTER_BACKEND)

        grammar_finder = TreeHaver::GrammarFinder.new(:go)
        grammar_finder.register! if grammar_finder.available?

        BACKEND_REGISTRY.registered = true
      end
    end

    def go_feature_profile
      {family: "go", supported_dialects: ["go"], supported_policies: [DESTINATION_PREFERRED_ARRAY_POLICY]}
    end

    def available_go_backends
      go_backend_available_for_analysis?(TREE_SITTER_BACKEND.id) ? [TREE_SITTER_BACKEND] : []
    end

    def go_backend_feature_profile(backend: nil)
      requested = requested_tree_sitter_backend_id(backend)
      unless go_backend_available_for_analysis?(requested)
        return unsupported_feature_result("Unsupported Go backend #{requested}.")
      end

      go_feature_profile.merge(
        backend: requested,
        backend_ref: TREE_SITTER_BACKEND.to_h,
        supports_dialects: true
      )
    end

    def go_plan_context(backend: nil)
      profile = go_backend_feature_profile(backend: backend)
      return profile if profile[:ok] == false

      {
        family_profile: go_feature_profile,
        feature_profile: {
          backend: profile[:backend],
          supports_dialects: true,
          supported_policies: profile[:supported_policies]
        }
      }
    end

    def parse_go(source, dialect)
      unless go_backend_available_for_analysis?(nil)
        diagnostic_backend = TreeHaver.current_backend_id || "tree-sitter"
        return unsupported_feature_result("Unsupported Go backend #{diagnostic_backend}.")
      end
      return analyze_go_module(source) if dialect == "go"

      unsupported_feature_result("Unsupported Go dialect #{dialect}.")
    end

    def go_backend_available_for_analysis?(backend_id)
      register_backend!

      if backend_id.to_s.empty?
        TreeHaver.parser_for(:go, backend_type: :tree_sitter)
      else
        TreeHaver.with_backend(backend_id) { TreeHaver.parser_for(:go, backend_type: :tree_sitter) }
      end
      true
    rescue TreeHaver::Error, ArgumentError
      false
    end

    def requested_tree_sitter_backend_id(backend)
      return backend.to_s unless backend.to_s.empty?

      contextual = TreeHaver.current_backend_id || ENV["TREE_HAVER_BACKEND"]
      return TREE_SITTER_BACKEND.id if contextual.to_s.empty? || contextual.to_s == "auto"
      return TREE_SITTER_BACKEND.id if contextual.to_s == "rust_tslp"

      contextual.to_s
    end
    private_class_method :requested_tree_sitter_backend_id

    def match_go_owners(template, destination)
      Ast::Merge::OwnerSelection.match_by_path(template, destination)
    end

    def merge_provider
      @merge_provider ||= Provider.new
    end

    def register_provider!(replace: false)
      Ast::Merge.register_provider(merge_provider, replace: replace)
    end

    def rust_host_provider
      @rust_host_provider ||= RustHostProvider.new
    end

    def register_rust_host_provider!(replace: false)
      Ast::Merge.register_provider(rust_host_provider, replace: replace)
    end

    def merge_go(template_source, destination_source, dialect)
      return unsupported_feature_result("Unsupported Go dialect #{dialect}.") unless dialect == "go"

      sources = [template_source, destination_source]
      return core_merge_go(*sources) unless sources.all? { |source| go_snippet?(source) }

      bom = destination_source.start_with?(UTF8_BOM) ? UTF8_BOM : ""
      result = core_merge_go(*sources.map { |source| "#{SNIPPET_PACKAGE}#{source.delete_prefix(UTF8_BOM)}" })
      return result unless result.fetch(:ok)

      output = result.fetch(:output)
      raise Ast::Merge::Error, "Core changed the synthetic Go package" unless output.start_with?(SNIPPET_PACKAGE)

      result.merge(output: "#{bom}#{output.delete_prefix(SNIPPET_PACKAGE)}")
    end

    def core_merge_go(template_source, destination_source)
      template_merge_result(
        rust_host_provider.merge2(dialect: :go, incoming_source: template_source, current_source: destination_source)
      )
    end
    private_class_method :core_merge_go

    def template_merge_result(result)
      diagnostics = result.fetch(:diagnostics).map do |diagnostic|
        current = diagnostic.dig(:typed_record, :canonical, :source_refs)&.any? { |ref| ref[:role] == :current }
        category = diagnostic.fetch(:category).to_s
        category = "destination_parse_error" if category == "parse_error" && current
        {severity: diagnostic.fetch(:severity).to_s, category: category, message: diagnostic.fetch(:message)}
      end
      return {ok: false, diagnostics: diagnostics, policies: []} unless result.fetch(:ok)

      {ok: true, diagnostics: [], output: result.fetch(:output), policies: [DESTINATION_PREFERRED_ARRAY_POLICY]}
    end
    private_class_method :template_merge_result

    # A complete file opens with a package clause. Sources that do not parse go
    # to the core unwrapped so its diagnostics match the original bytes.
    def go_snippet?(source)
      analysis = FileAnalysis.new(source.delete_prefix(UTF8_BOM), require_package: false)
      analysis.errors.empty? && analysis.declarations.none? { |wrapper| wrapper.node.type == "package_clause" }
    end
    private_class_method :go_snippet?

    # rubocop:disable Metrics/AbcSize, Metrics/MethodLength -- one AST pass builds the legacy owner projection
    def analyze_go_module(source)
      analysis = FileAnalysis.new(source, require_package: false)
      raise analysis.errors.first unless analysis.errors.empty?

      imports = []
      declarations = []
      analysis.declarations.each do |wrapper|
        case wrapper.node.type
        when "import_declaration"
          signature = wrapper.signature

          imports << {
            path: "/imports/#{imports.length}",
            owner_kind: "import",
            match_key: (signature.first == :import) ? signature.last.last : signature,
            text: "#{wrapper.source_text}\n"
          }
        when "function_declaration", "method_declaration", "type_declaration", "const_declaration", "var_declaration"
          name = legacy_declaration_key(wrapper.signature)
          declarations << {
            path: "/declarations/#{name}",
            owner_kind: "declaration",
            match_key: name,
            text: "#{wrapper.source_text}\n"
          }
        end
      end

      {
        ok: true,
        diagnostics: [],
        analysis: {
          kind: "go",
          dialect: "go",
          imports: imports,
          declarations: declarations,
          owners: owner_views(imports + declarations)
        },
        policies: []
      }
    rescue TreeHaver::Error, StandardError => e
      parse_failure_result(e)
    end
    # rubocop:enable Metrics/AbcSize, Metrics/MethodLength
    private_class_method :analyze_go_module

    def legacy_declaration_key(signature)
      return "#{signature.fetch(1)}.#{signature.fetch(2)}" if signature.first == :method

      signature.last
    end
    private_class_method :legacy_declaration_key

    def parse_failure_result(error)
      {ok: false,
       diagnostics: [{severity: "error", category: "parse_error", message: error.message}],
       policies: []}
    end
    private_class_method :parse_failure_result

    def owner_view(item)
      item.slice(:path, :owner_kind, :match_key)
    end
    private_class_method :owner_view

    def owner_views(items)
      items.map { |item| owner_view(item) }
    end
    private_class_method :owner_views

    def unsupported_feature_result(message)
      {
        ok: false,
        diagnostics: [{severity: "error", category: "unsupported_feature", message: message}],
        policies: []
      }
    end
    private_class_method :unsupported_feature_result
  end
end
# rubocop:enable Metrics/ModuleLength

Go::Merge.register_backend!
Go::Merge.register_provider!
