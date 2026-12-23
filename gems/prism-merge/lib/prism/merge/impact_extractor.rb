# frozen_string_literal: true

require "set"
require "ast/merge"
require "tree_haver"


module Prism
  module Merge
    # Ruby symbol/call-graph extraction for Ast::Merge::Impact, built on SM
    # primitives:
    # - Prism::Merge::FileAnalysis (Prism parsing + comment/error handling)
    # - Prism::Merge::NodeWrapper (canonical node typing)
    # - TreeHaver::Backends::Prism::Node#canonical_ast_fingerprint (comment/span-free AST hashing)
    module ImpactExtractor
      DYNAMIC_DISPATCH_METHODS = %i[
        send public_send __send__ eval instance_eval class_eval module_eval
        const_get define_method define_singleton_method alias_method module_function
      ].freeze

      module_function

      # Extract symbol definitions, call sites, and dynamic escapes from Ruby source.
      #
      # @param source [String]
      # @param file [String]
      # @return [Ast::Merge::Impact::FileFacts]
      def extract(source, file: "<memory>")
        analysis = FileAnalysis.new(source)
        parse_errors = analysis.errors.map(&:message)

        unless analysis.valid?
          return Ast::Merge::Impact::FileFacts.new(
            file: file,
            language: "ruby",
            symbols: [],
            calls: [],
            dynamic_escapes: [],
            parse_errors: parse_errors
          )
        end

        symbols = []
        calls = []
        escapes = []

        root_prism = analysis.parse_result.value
        walk_scope(root_prism, source: source, file: file, scope: [], singleton_class: false, symbols: symbols)
        collect_calls(root_prism, file: file, calls: calls, escapes: escapes)

        Ast::Merge::Impact::FileFacts.new(
          file: file,
          language: "ruby",
          symbols: symbols,
          calls: calls,
          dynamic_escapes: escapes,
          parse_errors: parse_errors
        )
      end

      def walk_scope(node, source:, file:, scope:, singleton_class:, symbols:)
        return unless node

        statements = extract_statements(node)
        visibility = :public

        statements.each do |stmt|
          wrapper = NodeWrapper.wrap(stmt, backend: :prism)
          case wrapper.canonical_type
          when :const, :constant_write
            next unless stmt.is_a?(::Prism::ConstantWriteNode)
            symbols << declaration(scope.join("::"), "::", stmt.name.to_s, stmt, file,
              fingerprint(stmt.value, source), "constant", true)
          when :call
            if stmt.receiver.nil? && %i[attr_reader attr_writer attr_accessor].include?(stmt.name)
              literals(stmt).each do |name|
                names = []
                names << name unless stmt.name == :attr_writer
                names << "#{name}=" unless stmt.name == :attr_reader
                names.each do |method|
                  symbols << declaration(scope.join("::"), singleton_class ? "." : "#",
                    method, stmt, file, "attribute", "method", visibility == :public)
                end
              end
            end
            if stmt.receiver.nil? && %i[public private protected private_class_method public_class_method].include?(stmt.name)
              sep = singleton_class || stmt.name.to_s.end_with?("_class_method") ? "." : "#"
              literals(stmt).each do |name|
                id = "#{scope.join("::")}#{sep}#{name}"
                index = symbols.rindex { |sym| sym.id == id }
                symbols[index] = symbols[index].with(exported: stmt.name.to_s.start_with?("public")) if index
              end
            end
            if stmt.receiver.nil? && %i[public private protected].include?(stmt.name)
              if stmt.arguments.nil?
                visibility = stmt.name
              else
                stmt.arguments.arguments.each do |arg|
                  arg_wrapper = NodeWrapper.wrap(arg, backend: :prism)
                  if arg_wrapper.def?
                    symbols << build_symbol(
                      arg,
                      source: source,
                      file: file,
                      scope: scope,
                      singleton_class: singleton_class,
                      exported: stmt.name == :public
                    )
                  end
                end
              end
            end
          when :class, :module
            const_name = stmt.constant_path.slice
            walk_scope(
              stmt.body,
              source: source,
              file: file,
              scope: scope + [const_name],
              singleton_class: false,
              symbols: symbols
            )
          when :singleton_class
            walk_scope(
              stmt.body,
              source: source,
              file: file,
              scope: scope,
              singleton_class: true,
              symbols: symbols
            )
          when :def
            symbols << build_symbol(
              stmt,
              source: source,
              file: file,
              scope: scope,
              singleton_class: singleton_class,
              exported: !stmt.receiver.nil? || visibility == :public
            )
          end
        end
      end
      private_class_method :walk_scope

      def extract_statements(node)
        if node.is_a?(::Prism::ProgramNode)
          node.statements&.body || []
        elsif node.is_a?(::Prism::StatementsNode)
          node.body
        elsif node.respond_to?(:body) && node.body.is_a?(::Prism::StatementsNode)
          node.body.body
        else
          []
        end
      end
      private_class_method :extract_statements

      def build_symbol(def_node, source:, file:, scope:, singleton_class:, exported:)
        name = def_node.name.to_s
        is_singleton = !def_node.receiver.nil? || singleton_class
        owner = scope.join("::")
        if def_node.receiver && !def_node.receiver.is_a?(::Prism::SelfNode)
          owner = def_node.receiver.slice.delete_prefix("::")
        end
        prefix = owner.empty? ? "" : owner + (is_singleton ? "." : "#")
        id = prefix + name
        params = def_node.parameters
        signature = signature_for(params)
        defaults = params ? (params.optionals + params.keywords).filter_map do |param|
          fingerprint(param.value, source) if param.respond_to?(:value)
        end : []
        body_fingerprint = ([fingerprint(def_node.body, source)] + defaults).join(":")
        callees = Set.new
        [params, def_node.body].compact.each { |node| collect_body_callees(node, callees, prefix) }

        Ast::Merge::Impact::SymbolRecord.new(
          id: id,
          name: name,
          kind: is_singleton ? "singleton_method" : "method",
          signature: signature,
          body_fingerprint: body_fingerprint,
          callees: callees.to_a.sort,
          exported: exported,
          file: file,
          line: def_node.location.start_line
        )
      end
      private_class_method :build_symbol

      def literals(stmt)
        Array(stmt.arguments&.arguments).filter_map do |arg|
          arg.unescaped if arg.is_a?(::Prism::SymbolNode) || arg.is_a?(::Prism::StringNode)
        end
      end

      def fingerprint(node, source)
        return "empty" unless node

        TreeHaver::Backends::Prism::Node.new(node, source).canonical_ast_fingerprint
      end

      def declaration(owner, sep, name, node, file, body, kind, exported)
        signature = signature_for(nil)
        signature = signature.merge(min: 1, max: 1) if name.end_with?("=")
        Ast::Merge::Impact::SymbolRecord.new(
          id: owner.empty? ? name : owner + sep + name, name: name, kind: kind,
          signature: signature, body_fingerprint: body, callees: [], exported: exported,
          file: file, line: node.location.start_line
        )
      end

      def signature_for(params)
        min = params ? params.requireds.size + params.posts.size : 0
        forwarding = params&.keyword_rest.is_a?(::Prism::ForwardingParameterNode)
        keywords = Array(params&.keywords)
        {
          min: min,
          max: (min + Array(params&.optionals).size unless params&.rest || forwarding),
          required: keywords.grep(::Prism::RequiredKeywordParameterNode).map(&:name).sort,
          allowed: (keywords.map(&:name).sort unless forwarding || params&.keyword_rest.is_a?(::Prism::KeywordRestParameterNode))
        }
      end

      def constant?(node)
        node.is_a?(::Prism::ConstantReadNode) || node.is_a?(::Prism::ConstantPathNode)
      end

      def target(node, prefix = nil)
        receiver = node.receiver
        if receiver.nil? || receiver.is_a?(::Prism::SelfNode)
          return prefix + node.name.to_s if prefix
        elsif constant?(receiver)
          return "#{receiver.slice.delete_prefix("::")}.#{node.name}"
        elsif receiver.is_a?(::Prism::CallNode) && receiver.name == :new && constant?(receiver.receiver)
          return "#{receiver.receiver.slice.delete_prefix("::")}##{node.name}"
        end
        nil
      end

      def collect_body_callees(node, callees, prefix)
        if node.is_a?(::Prism::CallNode)
          callee = target(node, prefix)
          callees << callee if callee
        elsif constant?(node)
          callees << node.slice.delete_prefix("::")
          callees << prefix.chop + "::" + node.slice unless prefix.empty?
        end
        node.compact_child_nodes.each { |child| collect_body_callees(child, callees, prefix) }
      end

      def shape(node)
        args = Array(node.arguments&.arguments)
        return if args.any? { |arg| arg.is_a?(::Prism::SplatNode) || arg.is_a?(::Prism::ForwardingArgumentsNode) }

        keywords = args.last if args.last.is_a?(::Prism::KeywordHashNode)
        keys = Array(keywords&.elements).map do |pair|
          return unless pair.is_a?(::Prism::AssocNode) && pair.key.is_a?(::Prism::SymbolNode)

          pair.key.unescaped.to_sym
        end
        {count: args.size - (keywords ? 1 : 0), keys: keys}
      end

      def collect_calls(node, file:, calls:, escapes:)
        return unless node

        wrapper = NodeWrapper.wrap(node, backend: :prism)
        if constant?(node)
          calls << Ast::Merge::Impact::CallSite.new(node.name.to_s, nil, file,
            node.location.start_line, node.location.start_offset, node.slice.delete_prefix("::"), nil)
        elsif wrapper.call?
          name = node.name.to_s
          line = node.location.start_line
          qualifier = if node.receiver && !node.receiver.is_a?(::Prism::SelfNode)
            node.receiver.slice.strip
          end

          if DYNAMIC_DISPATCH_METHODS.include?(node.name)
            escapes << Ast::Merge::Impact::DynamicEscape.new(
              kind: name,
              file: file,
              line: line,
              snippet: node.slice.lines.first.to_s.strip
            )
          end

          unless %i[public private protected require require_relative].include?(node.name) && node.receiver.nil?
            calls << Ast::Merge::Impact::CallSite.new(
              name: name,
              qualifier: qualifier,
              target: target(node),
              offset: node.location.start_offset,
              shape: shape(node),
              file: file,
              line: line
            )
          end
        end

        node.compact_child_nodes.each { |child| collect_calls(child, file: file, calls: calls, escapes: escapes) }
      end
      private_class_method :collect_calls
    end
  end
end
