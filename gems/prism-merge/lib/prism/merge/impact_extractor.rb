# frozen_string_literal: true

require "ast/merge"
require "tree_haver"

module Prism
  module Merge
    # Ruby fact extraction for Ast::Merge::Impact, built on
    # Prism::Merge::FileAnalysis (parsing and error handling) and
    # TreeHaver::Backends::Prism::Node#canonical_ast_fingerprint (comment-free,
    # span-free AST hashing).
    #
    # One pass over the tree records declared scopes with their ancestry,
    # declared symbols, call sites with what is statically known about their
    # receiver, and the constructs the static model cannot follow.
    module ImpactExtractor
      # Fingerprint of a method removed with `undef`.
      UNDEFINED = "undefined"
      SEND_METHODS = %i[send public_send __send__].freeze
      EVAL_METHODS = %i[eval instance_eval class_eval module_eval].freeze
      LOOKUP_METHODS = %i[const_get method public_method instance_method constantize safe_constantize].freeze
      IGNORED_CALLS = %i[require require_relative].freeze
      PRIVATE_BY_DEFAULT = %w[initialize initialize_copy method_missing respond_to_missing?].freeze
      PROTECTED = Ast::Merge::Impact::PROTECTED
      MAIN = Ast::Merge::Impact::MAIN
      # Class-body calls the model follows; anything else is load-time code.
      DECLARATIONS = %i[
        public private protected private_class_method public_class_method module_function
        private_constant public_constant attr_reader attr_writer attr_accessor attr include extend prepend
        alias_method undef_method remove_method define_method define_singleton_method
        def_delegators def_instance_delegators def_delegator def_instance_delegator delegate
        require require_relative
      ].freeze
      # The core class of each literal.
      LITERAL_CLASSES = {
        ::Prism::StringNode => "String", ::Prism::InterpolatedStringNode => "String",
        ::Prism::SymbolNode => "Symbol", ::Prism::InterpolatedSymbolNode => "Symbol",
        ::Prism::IntegerNode => "Integer", ::Prism::FloatNode => "Float", ::Prism::RationalNode => "Rational",
        ::Prism::ImaginaryNode => "Complex", ::Prism::ArrayNode => "Array", ::Prism::HashNode => "Hash",
        ::Prism::RangeNode => "Range", ::Prism::RegularExpressionNode => "Regexp",
        ::Prism::InterpolatedRegularExpressionNode => "Regexp", ::Prism::TrueNode => "TrueClass",
        ::Prism::FalseNode => "FalseClass", ::Prism::NilNode => "NilClass", ::Prism::LambdaNode => "Proc"
      }.freeze
      INTERPOLATED_NODES = [
        ::Prism::InterpolatedStringNode, ::Prism::InterpolatedSymbolNode,
        ::Prism::InterpolatedRegularExpressionNode, ::Prism::InterpolatedXStringNode
      ].freeze
      OPERATOR_WRITES = [
        ::Prism::InstanceVariableOperatorWriteNode, ::Prism::ClassVariableOperatorWriteNode,
        ::Prism::GlobalVariableOperatorWriteNode, ::Prism::ConstantOperatorWriteNode,
        ::Prism::ConstantPathOperatorWriteNode
      ].freeze
      HOOKS = {include: "included", extend: "extended", prepend: "prepended"}.freeze
      BLOCK_EVALS = %i[class_eval module_eval class_exec module_exec].freeze
      CONCERN = "ActiveSupport::Concern"
      MAX_CHAIN = 4
      TAG_PRIVATE = /@api\s+private\b|@private\b|:nodoc:/
      TAG_DEPRECATED = /@deprecated\b/
      FROZEN_STRINGS = /\A#.*\bfrozen[_-]string[_-]literal\s*:\s*true\b/i

      module_function

      # Extract scopes, symbols, call sites and dynamic escapes from Ruby source.
      #
      # @param source [String]
      # @param file [String]
      # @return [Ast::Merge::Impact::FileFacts]
      def extract(source, file: "<memory>")
        analysis = FileAnalysis.new(source)
        parse_errors = analysis.errors.map(&:message)
        walker = Walker.new(source, file)
        return walker.facts(parse_errors) unless analysis.valid?

        walker.walk(analysis.parse_result.value)
        reads, writes = globals(analysis.parse_result.value)
        facts = walker.facts(parse_errors)
        facts.with(global_reads: reads, global_writes: writes, tags: tags(analysis.parse_result.comments, source, facts))
      end

      # What the comments say about each declaration: the comment lines right
      # above it, and a comment after it on its own line.
      #
      # @param comments [Array<Prism::Comment>]
      # @param source [String]
      # @param facts [Ast::Merge::Impact::FileFacts]
      # @return [Array<Ast::Merge::Impact::TagRecord>]
      def tags(comments, source, facts)
        lines = source.lines
        text = {}
        above = {}
        comments.each do |comment|
          location = comment.location
          next unless location.start_line == location.end_line

          text[location.start_line] = location.slice
          above[location.start_line] = lines[location.start_line - 1].to_s.lstrip.start_with?("#")
        end
        declared = facts.symbols.map { |record| [record.id, record.line] } + (facts.scopes || []).map { |scope| [scope.id, scope.line] }
        declared.uniq.flat_map do |id, line|
          said = [text[line]]
          cursor = line - 1
          while above[cursor]
            said << text[cursor]
            cursor -= 1
          end
          said = said.compact.join("\n")
          found = []
          found << "private" if said.match?(TAG_PRIVATE)
          found << "deprecated" if said.match?(TAG_DEPRECATED)
          found.map { |tag| Ast::Merge::Impact::TagRecord.new(id: id, tag: tag) }
        end.concat(facts.tags).uniq.sort_by { |record| [record.id, record.tag] }
      end

      # The global variables a file reads and assigns, each list sorted.
      #
      # @param root [Prism::Node]
      # @return [Array(Array<String>, Array<String>)]
      def globals(root)
        reads = Set.new
        writes = Set.new
        queue = [root]
        until queue.empty?
          node = queue.pop
          kind = node.class.name.split("::").last
          if kind.start_with?("GlobalVariable")
            ((kind == "GlobalVariableReadNode") ? reads : writes) << node.name.to_s
          end
          queue.concat(node.compact_child_nodes)
        end
        [reads.sort, writes.sort]
      end

      # Single-file tree walk. Internal; use {ImpactExtractor.extract}.
      class Walker
        Impact = Ast::Merge::Impact

        # Per class-body mutable state.
        State = Struct.new(:visibility, :module_function, :mixins, :residue)

        # Where the walk currently is. `scope` is the enclosing class or module
        # id, `owner` the enclosing method id.
        Context = Struct.new(
          :nesting, :scope, :singleton, :owner, :owner_name, :self_singleton, :in_block, :locals, :state, :constant,
          :params
        ) do
          def with(**changes)
            self.class.new(**to_h.merge(changes))
          end
        end

        REQUIRES = %i[require require_relative].freeze
        LOADERS = %i[require require_relative load].freeze
        # Marks a typed local that holds a class, where it otherwise holds an instance of one.
        CLASS_LOCAL = "class "
        DESCRIBERS = %i[describe context fdescribe fcontext xdescribe xcontext].freeze

        def initialize(source, file)
          @source = source
          @file = file
          @symbols = []
          @built = Hash.new(0)
          @described = []
          @scopes = []
          @calls = []
          @escapes = []
          @mixins = []
          @returns = []
          @requires = []
          @autoloads = []
          @dynamic_loads = []
          @hidden = []
          @ivar_writes = []
          @ivars = Hash.new { |map, key| map[key] = Set.new }
          # The magic comment only counts in the leading comment block.
          @frozen_strings = source.each_line.take_while { |line| line.strip.empty? || line.lstrip.start_with?("#") }
            .any? { |line| line.lstrip.match?(FROZEN_STRINGS) }
        end

        def walk(program)
          visit(program, Context.new(
            nesting: [], scope: nil, singleton: false, owner: nil, owner_name: nil,
            self_singleton: false, in_block: false, locals: {}, state: State.new(:public, false, nil), constant: nil
          ))
          residue = residue(program.statements)
          return if residue.empty?

          @scopes << Impact::ScopeRecord.new(
            id: MAIN, kind: "module", superclass: nil, includes: [], extends: [], prepends: [], nesting: [],
            file: @file, line: residue.first.location.start_line, body_fingerprint: residue_fingerprint(residue)
          )
        end

        def facts(parse_errors)
          # A later definition replaces an `undef` marker.
          defined = @symbols.reject { |symbol| symbol.body_fingerprint == UNDEFINED }.to_set(&:id)
          @symbols.reject! { |symbol| symbol.body_fingerprint == UNDEFINED && defined.include?(symbol.id) }
          Impact::FileFacts.new(
            file: @file,
            language: "ruby",
            symbols: @symbols,
            calls: @calls.map { |call| settle(call) },
            dynamic_escapes: @escapes.map { |escape| escape.with(call: escape.call && settle(escape.call)) },
            parse_errors: parse_errors,
            scopes: @scopes,
            mixins: @mixins,
            returns: settled_returns,
            ivars: @ivar_writes,
            requires: @requires,
            autoloads: @autoloads,
            dynamic_loads: @dynamic_loads.uniq,
            tags: @hidden.uniq.map { |id| Impact::TagRecord.new(id: id, tag: "private") }
          )
        end

        private

        def visit(node, ctx)
          case node
          when nil then nil
          when ::Prism::ClassNode, ::Prism::ModuleNode then visit_scope(node, ctx)
          when ::Prism::SingletonClassNode then visit_singleton_class(node, ctx)
          when ::Prism::DefNode then visit_def(node, ctx)
          when ::Prism::CallNode then visit_call(node, ctx)
          when ::Prism::AliasMethodNode then visit_alias(node, ctx)
          when ::Prism::UndefNode
            if ctx.scope && ctx.owner.nil?
              node.names.grep(::Prism::SymbolNode).each { |name| undefine(name.unescaped, node, ctx, marker: true) }
            end
          when ::Prism::ConstantWriteNode, ::Prism::ConstantOrWriteNode, ::Prism::ConstantPathWriteNode
            visit_constant_write(node, ctx)
          when ::Prism::ConstantReadNode, ::Prism::ConstantPathNode then visit_constant(node, ctx)
          when ::Prism::SuperNode, ::Prism::ForwardingSuperNode then visit_super(node, ctx)
          when ::Prism::LocalVariableWriteNode, ::Prism::LocalVariableOrWriteNode then visit_local_write(node, ctx)
          when ::Prism::LocalVariableOperatorWriteNode, ::Prism::LocalVariableAndWriteNode,
            ::Prism::LocalVariableTargetNode
            if node.is_a?(::Prism::LocalVariableOperatorWriteNode)
              implicit_call(node, ctx, node.binary_operator, local_type(node.name, ctx) || ["unknown", nil], 1)
            end
            ctx.locals.delete(node.name)
            visit_children(node, ctx)
          when *OPERATOR_WRITES
            implicit_call(node, ctx, node.binary_operator, ["unknown", nil], 1)
            visit_children(node, ctx)
          when *INTERPOLATED_NODES
            node.parts.grep(::Prism::EmbeddedStatementsNode).each do |part|
              value = part.statements&.body&.last
              implicit_call(part, ctx, :to_s, receiver_info(value, ctx), 0, value) if value
            end
            visit_children(node, ctx)
          when ::Prism::BlockArgumentNode
            value = node.expression
            if value.is_a?(::Prism::SymbolNode)
              # `&:name` calls `name` on whatever the block receives.
              implicit_call(node, ctx, value.unescaped, ["unknown", nil], nil)
            elsif value
              implicit_call(node, ctx, :to_proc, receiver_info(value, ctx), 0, value)
            end
            visit_children(node, ctx)
          when ::Prism::SplatNode
            value = node.expression
            implicit_call(node, ctx, :to_a, receiver_info(value, ctx), 0, value) if value && !target?(value)
            visit_children(node, ctx)
          when ::Prism::AssocSplatNode
            value = node.value
            implicit_call(node, ctx, :to_hash, receiver_info(value, ctx), 0, value) if value && !target?(value)
            visit_children(node, ctx)
          when ::Prism::ForNode
            implicit_call(node, ctx, :each, receiver_info(node.collection, ctx), 0, node.collection)
            visit_children(node, ctx)
          when ::Prism::WhenNode
            node.conditions.each do |condition|
              # A constant condition is already a constant reference.
              next if condition.is_a?(::Prism::SplatNode) || constant?(condition)

              implicit_call(condition, ctx, :===, receiver_info(condition, ctx), 1, condition)
            end
            visit_children(node, ctx)
          when ::Prism::CaseMatchNode
            if node.predicate
              info = receiver_info(node.predicate, ctx)
              implicit_call(node, ctx, :deconstruct, info, 0, node.predicate)
              implicit_call(node, ctx, :deconstruct_keys, info, 1, node.predicate)
            end
            visit_children(node, ctx)
          when ::Prism::MultiWriteNode
            value = node.value
            implicit_call(node, ctx, :to_ary, receiver_info(value, ctx), 0, value) unless value.is_a?(::Prism::ArrayNode)
            visit_children(node, ctx)
          when ::Prism::InstanceVariableWriteNode, ::Prism::InstanceVariableOrWriteNode
            @ivars[[ctx.scope, ctx.self_singleton, node.name]] << (constructed_constant(node.value) || :unknown)
            note_ivar(node.name, node.value, ctx)
            visit_children(node, ctx)
          when ::Prism::InstanceVariableOperatorWriteNode, ::Prism::InstanceVariableAndWriteNode,
            ::Prism::InstanceVariableTargetNode
            @ivars[[ctx.scope, ctx.self_singleton, node.name]] << :unknown
            note_ivar(node.name, nil, ctx)
            visit_children(node, ctx)
          when ::Prism::BlockNode, ::Prism::LambdaNode then visit_block(node, ctx)
          when ::Prism::CallOperatorWriteNode, ::Prism::CallOrWriteNode, ::Prism::CallAndWriteNode
            visit_compound_write(node, ctx, node.read_name, node.write_name, 0)
            implicit_call(node, ctx, node.binary_operator, ["unknown", nil], 1) if node.respond_to?(:binary_operator)
          when ::Prism::IndexOperatorWriteNode, ::Prism::IndexOrWriteNode, ::Prism::IndexAndWriteNode
            visit_compound_write(node, ctx, :[], :[]=, arguments(node).size)
            implicit_call(node, ctx, node.binary_operator, ["unknown", nil], 1) if node.respond_to?(:binary_operator)
          else visit_children(node, ctx)
          end
        end

        def visit_children(node, ctx)
          node.compact_child_nodes.each { |child| visit(child, ctx) }
        end

        def visit_block(node, ctx)
          locals = ctx.locals.dup
          parameter_names(node.parameters).each { |name| locals.delete(name) }
          visit_children(node, ctx.with(in_block: true, locals: locals))
        end

        def visit_scope(node, ctx)
          id = qualify(node.constant_path.slice, ctx)
          superclass = nil
          if node.is_a?(::Prism::ClassNode) && node.superclass
            superclass = constant_text(node.superclass)
            visit(node.superclass, ctx) if superclass
            # Subclassing runs the parent's `inherited` hook.
            implicit_call(node, ctx.with(scope: id, owner: nil), :inherited, ["const", superclass], 1) if superclass
            superclass ||= generated_class(node.superclass, id, ctx) || "<dynamic>".tap { visit(node.superclass, ctx) }
          end
          open_scope(id, node.is_a?(::Prism::ClassNode) ? "class" : "module", superclass, node, ctx) do |inner|
            inner.state.residue.concat(residue(node.body))
            visit(node.body, inner)
          end
        end

        # Statements of a class body or file that run at load time and are
        # not declarations the model follows.
        #
        # @return [Array<Prism::Node, String>] statements, and markers for
        #   the shape of the conditionals around them
        def residue(body)
          statements = body.is_a?(::Prism::StatementsNode) ? body.body : [body].compact
          statements.flat_map do |statement|
            case statement
            when ::Prism::IfNode, ::Prism::UnlessNode then conditional_residue(statement)
            when ::Prism::SingletonClassNode
              statement.expression.is_a?(::Prism::SelfNode) ? residue(statement.body) : [statement]
            when ::Prism::DefNode, ::Prism::ClassNode, ::Prism::ModuleNode, ::Prism::AliasMethodNode,
              ::Prism::UndefNode, ::Prism::ConstantWriteNode, ::Prism::ConstantOrWriteNode,
              ::Prism::ConstantPathWriteNode
              []
            when ::Prism::CallNode
              (statement.receiver.nil? && DECLARATIONS.include?(statement.name)) ? [] : [statement]
            else [statement]
            end
          end
        end

        # A conditional runs its condition and the statements of the branch
        # taken. The declarations in a branch are symbols like any other, so
        # only which branch declares what is load-time code.
        def conditional_residue(node, keyword = node.is_a?(::Prism::UnlessNode) ? "unless" : "if")
          found = [node.predicate, "#{keyword}(#{declared(node.statements)})", *residue(node.statements)]
          following = if node.is_a?(::Prism::UnlessNode)
            node.else_clause
          else
            node.respond_to?(:subsequent) ? node.subsequent : node.consequent
          end
          case following
          when ::Prism::ElseNode
            found.push("else(#{declared(following.statements)})", *residue(following.statements))
          when ::Prism::IfNode then found.concat(conditional_residue(following, "elsif"))
          end
          found << "end"
        end

        # The declarations directly in a branch, by what they declare.
        def declared(body)
          statements = body.is_a?(::Prism::StatementsNode) ? body.body : [body].compact
          statements.filter_map do |statement|
            case statement
            when ::Prism::DefNode then "def #{statement.receiver&.slice}.#{statement.name}"
            when ::Prism::ClassNode, ::Prism::ModuleNode then "scope #{statement.constant_path.slice}"
            when ::Prism::ConstantWriteNode, ::Prism::ConstantOrWriteNode then "const #{statement.name}"
            when ::Prism::ConstantPathWriteNode then "const #{statement.target.slice}"
            when ::Prism::AliasMethodNode, ::Prism::UndefNode then statement.slice.split.join(" ")
            when ::Prism::CallNode
              statement.slice.split.join(" ") if statement.receiver.nil? && DECLARATIONS.include?(statement.name)
            end
          end.join(";")
        end

        def residue_fingerprint(nodes)
          return if nodes.empty?

          nodes.map { |node| node.is_a?(String) ? node : fingerprint(node) }.join(":")
        end

        # @return ["class", "module", nil] what `Class.new` or `Module.new` builds
        def scope_builder(node)
          return unless node.is_a?(::Prism::CallNode) && node.name == :new && constant?(node.receiver)

          {"Class" => "class", "Module" => "module"}[node.receiver.slice.delete_prefix("::")]
        end

        # `Class.new(Parent) { ... }` and `Module.new { ... }`: the block is
        # the body of a class or module, named `id` when it is assigned to a
        # constant. The block does not open a lexical scope for constants.
        def built_scope(node, id, ctx)
          kind = scope_builder(node)
          # An anonymous one is told from its siblings by its place in its
          # scope, which a line number would not keep between two versions.
          id ||= "<#{kind} #{@file} #{ctx.scope || "main"} #{@built[ctx.scope] += 1}>"
          parent = arguments(node).first if kind == "class"
          superclass = parent && (constant_text(parent) || "<dynamic>")
          record_call(node, ctx)
          visit(node.arguments, ctx)
          # Subclassing runs the parent's `inherited` hook.
          implicit_call(node, ctx.with(scope: id, owner: nil), :inherited, ["const", superclass], 1) if parent && constant?(parent)
          open_scope(id, kind, superclass, node, ctx, lexical: false) do |inner|
            visit(node.block.body, inner) if node.block.is_a?(::Prism::BlockNode)
          end
          id
        end

        def open_scope(id, kind, superclass, node, ctx, lexical: true)
          state = State.new(:public, false, {include: [], extend: [], prepend: []}, [])
          yield ctx.with(
            nesting: lexical ? ctx.nesting + [id] : ctx.nesting, scope: id, singleton: false, owner: nil, owner_name: nil,
            self_singleton: true, in_block: false, locals: {}, state: state, constant: nil
          )
          if state.mixins[:extend].any? { |path| path.delete_prefix("::") == CONCERN }
            # ActiveSupport::Concern extends ClassMethods onto whatever includes the module.
            @mixins << Impact::MixinRecord.new(
              target: "::#{id}", nesting: ctx.nesting + [id], kind: "extend", path: "::#{id}::ClassMethods", hook: "included"
            )
          end
          @scopes << Impact::ScopeRecord.new(
            id: id, kind: kind, superclass: superclass, includes: state.mixins[:include],
            extends: state.mixins[:extend], prepends: state.mixins[:prepend], nesting: ctx.nesting,
            file: @file, line: node.location.start_line, body_fingerprint: residue_fingerprint(state.residue)
          )
        end

        def visit_singleton_class(node, ctx)
          return visit_children(node, ctx) if ctx.scope.nil? || !node.expression.is_a?(::Prism::SelfNode)

          visit(node.body, ctx.with(singleton: true, state: State.new(:public, false, ctx.state.mixins, [])))
        end

        # @return [String] the id of the declared method
        def visit_def(node, ctx, visibility: nil)
          name = node.name.to_s
          receiver = node.receiver
          singleton = ctx.singleton || !receiver.nil?
          scope = (receiver && !receiver.is_a?(::Prism::SelfNode)) ? receiver.slice.delete_prefix("::") : ctx.scope
          id = method_id(scope, name, singleton)
          copy = ctx.state.module_function && !singleton && scope
          visibility ||= default_visibility(ctx, name, receiver, copy)
          parameters = signature_for(node.parameters, node.body)
          record = add_symbol(
            id: id, name: name, kind: singleton ? "singleton_method" : "method", owner: scope.to_s,
            singleton: singleton, parameters: parameters, exported: visibility == :public, node: node,
            body_fingerprint: mark(callable_fingerprint(node.parameters, node.body), visibility)
          )
          if copy
            add_symbol(
              **record.to_h.except(:file, :line, :signature), id: method_id(scope, name, true),
              kind: "singleton_method", singleton: true, exported: true, alias_of: id, node: node
            )
          end
          escape("method_missing", node, ctx.with(owner: nil), nil) if name == "method_missing"
          hook_grants(node, scope, ctx) if singleton && scope && HOOKS.value?(name)
          note_return(id, node.body, ctx.with(scope: scope, self_singleton: singleton))

          inner = ctx.with(
            scope: scope, owner: id, owner_name: name, self_singleton: singleton, in_block: false, locals: {},
            params: ((name == "initialize" && !singleton) ? stable_parameters(node) : nil)
          )
          visit(node.parameters, inner)
          visit(node.body, inner)
          id
        end

        def default_visibility(ctx, name, receiver, module_function)
          return :public if receiver
          return :private if ctx.scope.nil? || module_function || PRIVATE_BY_DEFAULT.include?(name)

          ctx.state.visibility
        end

        # Private and protected both hide a method from outside callers, but
        # only protected lets another instance of the class call it.
        def mark(fingerprint, visibility)
          plain = fingerprint.delete_suffix(PROTECTED)
          (visibility == :protected) ? plain + PROTECTED : plain
        end

        def visit_call(node, ctx)
          return if node.receiver.nil? && ctx.owner.nil? && ctx.scope && declaration(node, ctx)
          return built_scope(node, nil, ctx) if ctx.owner.nil? && node.block.is_a?(::Prism::BlockNode) && scope_builder(node)

          record_call(node, ctx)
          late_mixins(node, ctx)
          visit(node.receiver, ctx) unless constant?(node.receiver)
          visit(node.arguments, ctx)
          subject = described(node)
          @described.push(subject) if subject
          visit(node.block, ctx)
          @described.pop if subject
        end

        # Class-body macros that declare symbols or ancestry.
        #
        # @return [Boolean] whether the call was handled here
        def declaration(node, ctx)
          args = arguments(node)
          case node.name
          when :public, :private, :protected
            if args.empty?
              ctx.state.visibility = node.name
              ctx.state.module_function = false
            else
              args.each { |arg| apply_visibility(arg, ctx, node.name) }
            end
          when :private_class_method, :public_class_method
            visibility = (node.name == :public_class_method) ? :public : :private
            args.each { |arg| apply_visibility(arg, ctx.with(singleton: true), visibility) }
          when :module_function
            if args.empty?
              ctx.state.module_function = true
            else
              literals(args).each { |name| add_module_function(name, node, ctx) }
            end
          when :private_constant, :public_constant
            literals(args).each { |name| export("#{ctx.scope}::#{name}", (node.name == :public_constant) ? :public : :private) }
          when :attr_reader, :attr_writer, :attr_accessor, :attr
            add_attributes(node, ctx, ctx.state.visibility)
          when :include, :extend, :prepend
            add_mixins(node, args, ctx)
            visit(node.arguments, ctx)
          when :alias_method
            names = literals(args)
            return dynamic_declaration(node, ctx) unless names.size == 2 && args.size == 2

            add_alias(names[0], names[1], node, ctx)
          when :undef_method, :remove_method
            names = literals(args)
            return dynamic_declaration(node, ctx) unless names.size == args.size

            names.each { |name| undefine(name, node, ctx, marker: node.name == :undef_method) }
          when :define_method, :define_singleton_method
            define_method(node, args, ctx)
          when :def_delegators, :def_instance_delegators
            literals(args.drop(1)).each { |name| add_delegator(name, args.first, node, ctx) }
          when :def_delegator, :def_instance_delegator
            names = literals(args.drop(1))
            add_delegator(names.last, args.first, node, ctx) if names.any?
          when :delegate
            return false unless args.last.is_a?(::Prism::KeywordHashNode)
            return dynamic_declaration(node, ctx) if args.last.slice.include?("prefix")

            literals(args[0...-1]).each { |name| add_delegator(name, args.last, node, ctx) }
          else
            return false
          end
          true
        end

        def dynamic_declaration(node, ctx)
          escape(node.name.to_s, node, ctx.with(owner: nil), nil)
          visit_children(node, ctx)
          true
        end

        def apply_visibility(arg, ctx, visibility)
          case arg
          when ::Prism::DefNode then visit_def(arg, ctx, visibility: visibility)
          when ::Prism::SymbolNode, ::Prism::StringNode
            export(method_id(ctx.scope, arg.unescaped, ctx.singleton), visibility)
          when ::Prism::ArrayNode then arg.elements.each { |element| apply_visibility(element, ctx, visibility) }
          when ::Prism::CallNode
            if %i[attr_reader attr_writer attr_accessor attr].include?(arg.name) && arg.receiver.nil?
              add_attributes(arg, ctx, visibility)
            else
              visit(arg, ctx)
            end
          else visit(arg, ctx)
          end
        end

        def export(id, visibility)
          index = @symbols.rindex { |symbol| symbol.id == id }
          unless index
            # A class or module is not a symbol of its own: keep the word.
            (visibility == :private) ? @hidden << id : @hidden.delete(id)
            return
          end

          symbol = @symbols[index]
          @symbols[index] = symbol.with(
            exported: visibility == :public, body_fingerprint: mark(symbol.body_fingerprint, visibility)
          )
        end

        def add_attributes(node, ctx, visibility)
          literals(arguments(node)).each do |name|
            names = []
            names << [name, 0] unless node.name == :attr_writer
            names << ["#{name}=", 1] unless %i[attr_reader attr].include?(node.name)
            unless %i[attr_reader attr].include?(node.name)
              # A writer lets anything be assigned from outside.
              @ivars[[ctx.scope, ctx.singleton, :"@#{name}"]] << :unknown
              note_ivar("@#{name}", nil, ctx.with(self_singleton: ctx.singleton))
            end
            names.each do |method, arity|
              add_symbol(
                id: method_id(ctx.scope, method, ctx.singleton), name: method, kind: "method",
                owner: ctx.scope.to_s, singleton: ctx.singleton, body_fingerprint: mark("attribute", visibility),
                parameters: Impact::CallableSignature.arity(arity), exported: visibility == :public, node: node
              )
            end
          end
        end

        # Mixins applied to a named class from outside its body:
        # `Const.extend(Mod)` and `Const.class_eval { extend Mod }`.
        def late_mixins(node, ctx)
          return unless constant?(node.receiver)

          # A bare mixin call in a class body is already a declaration there.
          declared = ctx.scope && ctx.owner.nil?
          each_mixin(node) do |call, kind, path|
            @mixins << Impact::MixinRecord.new(target: node.receiver.slice, nesting: ctx.nesting, kind: kind.to_s, path: path)
            implicit_call(call, ctx, HOOKS.fetch(kind), ["const", path], 1) unless declared && !call.equal?(node)
          end
        end

        # What an `included`, `extended` or `prepended` hook mixes into its
        # argument: `base.extend(ClassMethods)`.
        def hook_grants(node, scope, ctx)
          base = node.parameters&.requireds&.first
          return unless base.is_a?(::Prism::RequiredParameterNode)

          base_read = ->(value) { value.is_a?(::Prism::LocalVariableReadNode) && value.name == base.name }
          each_call(node.body) do |call|
            receiver = call.receiver
            singleton = receiver.is_a?(::Prism::CallNode) && receiver.name == :singleton_class && base_read.call(receiver.receiver)
            next unless singleton || base_read.call(receiver)

            each_mixin(call, self_path: "::#{scope}") do |_, kind, path|
              kind = :extend if singleton
              @mixins << Impact::MixinRecord.new(
                target: "::#{scope}", nesting: ctx.nesting, kind: kind.to_s, path: path, hook: node.name.to_s
              )
            end
          end
        end

        # Yields `[call, kind, path]` for each module `node` mixes into its
        # receiver, directly or through the statements of a `class_eval` block.
        def each_mixin(node, self_path: nil, &block)
          name = node.name
          args = arguments(node)
          if SEND_METHODS.include?(name)
            name = literals(args.first(1)).first&.to_sym
            args = args.drop(1)
          end
          if HOOKS.key?(name)
            args.each do |arg|
              path = constant?(arg) ? arg.slice : (self_path if arg.is_a?(::Prism::SelfNode))
              yield node, name, path if path
            end
          elsif BLOCK_EVALS.include?(name) && args.empty? && node.block.is_a?(::Prism::BlockNode)
            body = node.block.body
            statements = body.is_a?(::Prism::StatementsNode) ? body.body : []
            statements.each do |statement|
              next unless statement.is_a?(::Prism::CallNode) && statement.receiver.nil? && HOOKS.key?(statement.name)

              each_mixin(statement, self_path: self_path, &block)
            end
          end
        end

        # Every call in `node`, outside nested definitions.
        def each_call(node, &block)
          return unless node
          return if node.is_a?(::Prism::DefNode) || node.is_a?(::Prism::ClassNode) || node.is_a?(::Prism::ModuleNode)

          yield node if node.is_a?(::Prism::CallNode)
          node.compact_child_nodes.each { |child| each_call(child, &block) }
        end

        def add_mixins(node, args, ctx)
          kind = ctx.singleton ? :extend : node.name
          args.each do |arg|
            if arg.is_a?(::Prism::SelfNode)
              ctx.state.mixins[kind] << "::#{ctx.scope}"
            elsif constant?(arg)
              ctx.state.mixins[kind] << arg.slice
              implicit_call(node, ctx, HOOKS.fetch(node.name), ["const", arg.slice], 1)
            else
              escape(node.name.to_s, node, ctx.with(owner: nil), nil)
            end
          end
        end

        def add_module_function(name, node, ctx)
          id = method_id(ctx.scope, name, false)
          export(id, :private)
          add_symbol(
            id: method_id(ctx.scope, name, true), name: name, kind: "singleton_method", owner: ctx.scope.to_s,
            singleton: true, parameters: nil, body_fingerprint: "alias", exported: true, alias_of: id, node: node
          )
        end

        def add_alias(new_name, old_name, node, ctx)
          add_symbol(
            id: method_id(ctx.scope, new_name, ctx.singleton), name: new_name,
            kind: ctx.singleton ? "singleton_method" : "method", owner: ctx.scope.to_s, singleton: ctx.singleton,
            parameters: nil, body_fingerprint: "alias", exported: ctx.state.visibility == :public,
            alias_of: method_id(ctx.scope, old_name, ctx.singleton), node: node
          )
        end

        # Drop a method declared earlier in this file. `undef` also leaves a
        # private marker, which hides an inherited method of the same name.
        def undefine(name, node, ctx, marker:)
          id = method_id(ctx.scope, name, ctx.singleton)
          # An alias keeps the implementation it was made from.
          if (source = @symbols.reverse_each.find { |symbol| symbol.id == id })
            copied = source.to_h.slice(:signature, :parameters, :body_fingerprint, :alias_of)
            @symbols.map! { |symbol| (symbol.alias_of == id) ? symbol.with(**copied) : symbol }
          end
          @symbols.reject! { |symbol| symbol.id == id }
          return unless marker

          add_symbol(
            id: id, name: name, kind: ctx.singleton ? "singleton_method" : "method", owner: ctx.scope.to_s,
            singleton: ctx.singleton, parameters: nil, body_fingerprint: UNDEFINED, exported: false, node: node
          )
        end

        def add_delegator(name, target, node, ctx)
          add_symbol(
            id: method_id(ctx.scope, name, ctx.singleton), name: name,
            kind: ctx.singleton ? "singleton_method" : "method", owner: ctx.scope.to_s, singleton: ctx.singleton,
            parameters: nil, body_fingerprint: "delegate:#{target.slice}",
            exported: ctx.state.visibility == :public, node: node
          )
        end

        def define_method(node, args, ctx)
          name = literals(args.first(1)).first
          return dynamic_declaration(node, ctx) unless name

          singleton = ctx.singleton || node.name == :define_singleton_method
          body = node.block.is_a?(::Prism::BlockNode) ? node.block : args[1]
          block = body.is_a?(::Prism::BlockNode) || body.is_a?(::Prism::LambdaNode)
          parameters = block ? body.parameters : nil
          parameters = parameters.parameters if parameters.is_a?(::Prism::BlockParametersNode)
          id = method_id(ctx.scope, name, singleton)
          add_symbol(
            id: id, name: name, kind: singleton ? "singleton_method" : "method", owner: ctx.scope.to_s,
            singleton: singleton, parameters: block ? signature_for(parameters, body.body) : nil,
            body_fingerprint: block ? callable_fingerprint(parameters, body.body) : fingerprint(body),
            exported: ctx.state.visibility == :public, node: node
          )
          inner = ctx.with(
            owner: id, owner_name: name, self_singleton: singleton, in_block: false, locals: {}, params: nil
          )
          visit_children(body, inner) if body
        end

        def visit_alias(node, ctx)
          names = [node.new_name, node.old_name]
          if ctx.scope && ctx.owner.nil? && names.all?(::Prism::SymbolNode)
            add_alias(names[0].unescaped, names[1].unescaped, node, ctx)
          end
        end

        def visit_constant_write(node, ctx)
          if ctx.owner.nil?
            target = node.is_a?(::Prism::ConstantPathWriteNode) ? node.target.slice : node.name.to_s
            id = qualify(target, ctx)
            add_symbol(
              id: id, name: id.split("::").last, kind: "constant", owner: id.rpartition("::").first,
              singleton: false, parameters: nil, signature: "", body_fingerprint: fingerprint(node.value),
              exported: true, node: node
            )
            superclass = generated_class(node.value, id, ctx)
            return open_scope(id, "class", superclass, node, ctx) { nil } if superclass
            return built_scope(node.value, id, ctx) if scope_builder(node.value)

            # The value is computed by whatever it calls.
            return visit(node.value, ctx.with(constant: id))
          end
          visit(node.value, ctx)
        end

        # `Struct.new(:a, :b)` and `Data.define(:a, :b)` declare accessors on `id`.
        # Visits the call itself, with its block as the body of `id`.
        #
        # @return [String, nil] the generated superclass name
        def generated_class(node, id, ctx)
          return unless node.is_a?(::Prism::CallNode) && constant?(node.receiver)

          base = node.receiver.slice.delete_prefix("::")
          return if [["Struct", :new], ["Data", :define]].none?([base, node.name])

          inner = ctx.with(scope: id, singleton: false)
          literals(arguments(node)).each do |name|
            names = [[name, 0]]
            names << ["#{name}=", 1] if base == "Struct"
            names.each do |method, arity|
              add_symbol(
                id: method_id(id, method, false), name: method, kind: "method", owner: id, singleton: false,
                parameters: Impact::CallableSignature.arity(arity), body_fingerprint: "attribute",
                exported: true, node: node
              )
            end
          end
          visit(node.arguments, ctx)
          if node.block.is_a?(::Prism::BlockNode)
            visit(node.block.body, inner.with(
              nesting: ctx.nesting + [id], owner: nil, owner_name: nil, self_singleton: true, in_block: false,
              locals: {}, state: State.new(:public, false, {include: [], extend: [], prepend: []}, [])
            ))
          end
          base
        end

        def visit_constant(node, ctx)
          return visit(node.parent, ctx) unless constant?(node)

          path = node.slice
          note_loader(node)
          @calls << call_site(
            node, ctx, name: path.split("::").last, qualifier: nil, target: path.delete_prefix("::"),
            arguments: nil, dispatch: "constant", receiver_kind: "const", receiver_path: path
          )
        end

        def visit_super(node, ctx)
          if ctx.owner
            explicit = node.is_a?(::Prism::SuperNode)
            @calls << call_site(
              node, ctx, name: ctx.owner_name, qualifier: nil, target: nil,
              arguments: explicit ? shape(arguments(node)) : nil, dispatch: "super",
              receiver_kind: "self", receiver_path: nil
            )
          end
          visit_children(node, ctx)
        end

        def visit_local_write(node, ctx)
          value = node.value
          if ctx.owner.nil? && value.is_a?(::Prism::CallNode) && value.block.is_a?(::Prism::BlockNode) && scope_builder(value)
            # The local holds the class or module the block is the body of.
            return ctx.locals[node.name] = "#{CLASS_LOCAL}::#{built_scope(value, nil, ctx)}"
          end

          type = local_value(value, ctx)
          if type
            ctx.locals[node.name] = type
          else
            ctx.locals.delete(node.name)
          end
          visit(value, ctx)
        end

        # What a local assigned `value` holds: the path of the class it is an
        # instance of, or `CLASS_LOCAL` and the path of the class it is.
        def local_value(value, ctx)
          if scope_builder(value)
            # A class built without a body answers as its parent does.
            parent = arguments(value).first
            return (scope_builder(value) == "class" && constant?(parent)) ? "#{CLASS_LOCAL}#{parent.slice}" : nil
          end
          return instance_path(value, ctx) unless (path = class_path(value, ctx))

          "#{CLASS_LOCAL}#{path}"
        end

        # @return [Array(String, String), nil] the receiver kind and path a typed local stands for
        def local_type(name, ctx)
          type = ctx.locals[name] or return

          type.start_with?(CLASS_LOCAL) ? ["const", type.delete_prefix(CLASS_LOCAL)] : ["new", type]
        end

        # The path of the class or module `node` evaluates to, when known: a
        # constant, RSpec's `described_class`, or a local holding a class.
        def class_path(node, ctx)
          case node
          when ::Prism::LocalVariableReadNode
            kind, path = local_type(node.name, ctx)
            path if kind == "const"
          when ::Prism::CallNode
            @described.last if node.name == :described_class && node.receiver.nil? && node.arguments.nil?
          else constant_text(node)
          end
        end

        # The path of the class `node` builds an instance of: `<class>.new`.
        def instance_path(node, ctx)
          class_path(node.receiver, ctx) if node.is_a?(::Prism::CallNode) && node.name == :new && node.receiver
        end

        # RSpec example groups that describe a class: `described_class` is
        # the argument of the innermost one given a constant.
        def described(node)
          return unless DESCRIBERS.include?(node.name) && node.block.is_a?(::Prism::BlockNode)
          return unless node.receiver.nil? || node.receiver.slice.delete_prefix("::") == "RSpec"

          constant_text(arguments(node).first)
        end

        def record_call(node, ctx)
          name = node.name
          args = arguments(node)
          note_load(node, args, ctx)
          dynamic = nil
          if name == :const_get && constant?(node.receiver) && args.size == 1
            key = literals(args).first
            if key&.match?(/\A[[:upper:]]/)
              path = "#{node.receiver.slice}::#{key}"
              @calls << call_site(node, ctx, name: key, qualifier: nil, target: path.delete_prefix("::"),
                arguments: nil, dispatch: "constant", receiver_kind: "const", receiver_path: path)
              # Keep the method call too. A class can override const_get.
            end
          end
          if SEND_METHODS.include?(name)
            literal = literals(args.first(1)).first
            if literal
              name = literal.to_sym
              args = args.drop(1)
            else
              dynamic = node.name.to_s
            end
          elsif EVAL_METHODS.include?(name)
            dynamic = name.to_s if args.any?
          elsif LOOKUP_METHODS.include?(name)
            dynamic = name.to_s if args.any? && literals(args.first(1)).empty?
          elsif %i[define_method define_singleton_method alias_method].include?(name)
            return escape(name.to_s, node, ctx.with(owner: nil), nil)
          end
          return if IGNORED_CALLS.include?(name) && node.receiver.nil?

          if name == :using && node.receiver.nil? && args.size == 1 && constant?(args.first)
            # Refinements change what calls in this file resolve to.
            escape("using", node, ctx, call_site(
              node, ctx, name: "using", qualifier: nil, target: nil, arguments: nil, dispatch: "method",
              receiver_kind: "const", receiver_path: args.first.slice
            ))
          end
          kind, path = receiver_info(node.receiver, ctx)
          chain = if kind == "ivar"
            Impact::ReceiverChain.new(kind: "ivar", path: path.to_s, calls: [])
          elsif kind == "unknown"
            receiver_chain(node.receiver, ctx)
          end
          target = case kind
          when "const" then "#{path.delete_prefix("::")}.#{name}"
          when "new" then "#{path.delete_prefix("::")}##{name}"
          end
          call = call_site(
            node, ctx, name: name.to_s, qualifier: qualifier(node.receiver), target: target,
            bypass_visibility: %i[send __send__].include?(node.name),
            arguments: shape(args), dispatch: "method", receiver_kind: kind, receiver_path: path, chain: chain,
            arg_types: ((name == :new) ? argument_types(args, ctx) : nil)
          )
          member = literals(args.first(1)).first
          @calls.concat(member ? member_calls(call, member) : [call])
          # `a != b` and `a !~ b` are `==` and `=~` unless overridden.
          negated = {"!=" => "==", "!~" => "=~"}[call.name]
          @calls << call.with(name: negated, target: target&.sub(/[^.#]+\z/, negated)) if negated
          escape(dynamic, node, ctx, call) if dynamic
        end

        # A call Ruby makes on its own: string interpolation calls `to_s`,
        # `for` calls `each`, `when` calls `===`, `x += 1` calls `+`.
        def implicit_call(node, ctx, name, info, positional, receiver = nil)
          kind, path = info
          separator = {"const" => ".", "new" => "#"}[kind]
          @calls << call_site(
            receiver || node, ctx, name: name.to_s, qualifier: receiver && qualifier(receiver),
            target: separator && path && "#{path.delete_prefix("::")}#{separator}#{name}",
            arguments: positional && Impact::CallShape.new(positional: positional, keywords: []),
            dispatch: "method", receiver_kind: kind, receiver_path: path
          )
        end

        # What a reflective call with a literal member looks up.
        def member_calls(call, member)
          case call.name
          when "respond_to?", "method_defined?", "public_method_defined?", "private_method_defined?",
            "protected_method_defined?"
            [call.with(member_name: member)]
          when "method", "public_method", "instance_method", "public_instance_method"
            # The returned object runs the named method.
            instance = call.name.end_with?("instance_method")
            query = call.with(member_name: member)
            return [query] if instance && call.receiver_kind != "const"

            kind = instance ? "new" : call.receiver_kind
            separator = {"const" => ".", "new" => "#"}[kind]
            [query, call.with(
              name: member, arguments: nil, receiver_kind: kind, bypass_visibility: !call.name.start_with?("public"),
              target: separator && "#{call.receiver_path.delete_prefix("::")}#{separator}#{member}"
            )]
          when "const_defined?", "const_get"
            return [call.with(member_name: member)] unless member.include?("::")
            return [call] if call.receiver_kind != "const" || member.start_with?("::")

            # Every segment is looked up in the one before it.
            path = call.receiver_path
            member.split("::").map do |segment|
              step = call.with(receiver_path: path, member_name: segment)
              path = "#{path}::#{segment}"
              step
            end
          else [call]
          end
        end

        # `x.y += 1` and `x[k] ||= v` call both the reader and the writer.
        def visit_compound_write(node, ctx, reader, writer, positional)
          kind, path = receiver_info(node.receiver, ctx)
          {reader => positional, writer => positional + 1}.each do |name, count|
            implicit_call(node, ctx, name, [kind, path], count, node.receiver)
          end
          node.compact_child_nodes.each do |child|
            visit(child, ctx) unless child.equal?(node.receiver) && constant?(child)
          end
        end

        # What a call loads. Only a literal path is followed: `require
        # "a/#{name}"` names no file, and is recorded as a load the model
        # cannot follow. So is anything that can load a file by a computed
        # name: `load`, a computed `autoload`, a computed `const_get`.
        def note_load(node, args, ctx)
          name = node.name
          receiver = node.receiver
          bare = receiver.nil? || receiver.is_a?(::Prism::SelfNode)
          path = args.last
          note_loader(receiver) if receiver && constant?(receiver)
          if LOADERS.include?(name) && (bare || receiver.slice.delete_prefix("::") == "Kernel")
            beside = anchored(args.first) if args.size == 1 || (name == :load && args.size == 2)
            return @requires << Impact::RequireRecord.new(path: beside, relative: true) if beside

            literal = REQUIRES.include?(name) && args.size == 1 && path.is_a?(::Prism::StringNode)
            return dynamic_load(name, node) unless literal

            @requires << Impact::RequireRecord.new(path: path.unescaped, relative: name == :require_relative)
          elsif name == :require && receiver.slice.delete_prefix("::") == "Bundler"
            # It requires each gem by its name, which the model does not know.
            dynamic_load("Bundler.require", node)
          elsif name == :autoload
            const = args.first
            named = args.size == 2 && path.is_a?(::Prism::StringNode) && (bare || constant?(receiver)) &&
              (const.is_a?(::Prism::SymbolNode) || const.is_a?(::Prism::StringNode))
            return dynamic_load(name, node) unless named

            owner = bare ? ctx.scope : receiver.slice.delete_prefix("::")
            @autoloads << Impact::AutoloadRecord.new(const: [owner, const.unescaped].compact.join("::"), path: path.unescaped)
          elsif name == :const_get && !(args.first.is_a?(::Prism::SymbolNode) || args.first.is_a?(::Prism::StringNode))
            dynamic_load(name, node)
          end
        end

        # `"#{__dir__}/lib/version.rb"` names a file beside this one, as
        # `require_relative` does.
        #
        # @return [String, nil] the path after `__dir__/`
        def anchored(node)
          return unless node.is_a?(::Prism::InterpolatedStringNode) && node.parts.size > 1

          first, *rest = node.parts
          dir = first.is_a?(::Prism::EmbeddedStatementsNode) && first.statements&.body
          return unless dir && dir.size == 1 && dir.first.is_a?(::Prism::CallNode)
          return unless dir.first.name == :__dir__ && dir.first.receiver.nil? && dir.first.arguments.nil?
          return unless rest.all?(::Prism::StringNode)

          path = rest.map(&:unescaped).join
          path.delete_prefix("/") if path.start_with?("/")
        end

        # Zeitwerk loads files by the constants they are named for.
        def note_loader(constant)
          dynamic_load("Zeitwerk", constant) if constant.slice.delete_prefix("::").split("::").first == "Zeitwerk"
        end

        def dynamic_load(kind, node)
          @dynamic_loads << "#{kind} at #{@file}:#{node.location.start_line}"
        end

        def call_site(node, ctx, **fields)
          Impact::CallSite.new(
            file: @file, line: node.location.start_line, offset: node.location.start_offset,
            nesting: ctx.nesting, owner: ctx.owner || ctx.constant, self_scope: ctx.scope,
            self_singleton: ctx.self_singleton, in_block: ctx.in_block, **fields
          )
        end

        def escape(kind, node, ctx, call)
          @escapes << Impact::DynamicEscape.new(
            kind: kind, file: @file, line: node.location.start_line,
            snippet: node.slice.lines.first.to_s.strip, owner: ctx.owner, scope: ctx.scope, call: call
          )
        end

        # What is statically known about a receiver: `[kind, constant_path]`.
        def receiver_info(receiver, ctx)
          receiver = receiver.body.body.first if single_parenthesized?(receiver)
          case receiver
          when nil, ::Prism::SelfNode then ["self", nil]
          when ::Prism::LocalVariableReadNode then local_type(receiver.name, ctx) || ["unknown", nil]
          when ::Prism::InstanceVariableReadNode then ["ivar", receiver.name]
          when *LITERAL_CLASSES.keys then ["literal", "::#{LITERAL_CLASSES.fetch(receiver.class)}"]
          else
            if (path = class_path(receiver, ctx))
              ["const", path]
            elsif (constant = instance_path(receiver, ctx))
              ["new", constant]
            else
              ["unknown", nil]
            end
          end
        end

        # A method whose body ends in `Const.new(...)`, or in `@x ||= Const.new(...)`
        # or `@x = Const.new(...)`, and never returns early, returns a new `Const`.
        def note_return(id, body, ctx)
          return unless body.is_a?(::Prism::StatementsNode)

          last = body.body.last
          ivar = last.name if last.is_a?(::Prism::InstanceVariableOrWriteNode) || last.is_a?(::Prism::InstanceVariableWriteNode)
          path = constructed_constant(ivar ? last.value : last)
          return if path.nil? || returns_early?(body)

          record = Impact::ReturnRecord.new(symbol: id, path: path, nesting: ctx.nesting)
          @returns << [record, ivar && [ctx.scope, ctx.self_singleton, ivar]]
        end

        def returns_early?(node)
          return true if node.is_a?(::Prism::ReturnNode)
          return false if node.is_a?(::Prism::DefNode)

          node.compact_child_nodes.any? { |child| returns_early?(child) }
        end

        # A memoized return holds only when nothing else is assigned to the variable.
        def settled_returns
          @returns.filter_map do |record, ivar|
            record if ivar.nil? || @ivars[ivar].to_a == [record.path]
          end
        end

        # Positional parameters of a method, by position, that its body never
        # assigns: what they hold is what the caller passed.
        def stable_parameters(node)
          parameters = node.parameters
          return {} unless parameters

          positional = parameters.requireds + parameters.optionals
          names = positional.each_with_index.filter_map do |param, index|
            [param.name, index] if param.is_a?(::Prism::RequiredParameterNode) || param.is_a?(::Prism::OptionalParameterNode)
          end.to_h
          assigned_locals(node.body).each { |name| names.delete(name) }
          names
        end

        def assigned_locals(node)
          return [] unless node

          own = (node.type.start_with?("local_variable_") && !node.is_a?(::Prism::LocalVariableReadNode)) ? [node.name] : []
          own + node.compact_child_nodes.flat_map { |child| assigned_locals(child) }
        end

        def note_ivar(name, value, ctx)
          return unless ctx.scope

          constant = value && constructed_constant(value)
          position = ctx.params[value.name] if ctx.params && value.is_a?(::Prism::LocalVariableReadNode)
          @ivar_writes << Impact::IvarRecord.new(
            scope: ctx.scope, singleton: ctx.self_singleton, name: name.to_s,
            kind: constant ? "new" : (position ? "param" : "unknown"),
            path: constant, position: position, nesting: ctx.nesting
          )
        end

        # `[kind, path]` of each positional argument of a call to `new`.
        def argument_types(args, ctx)
          return unless shape(args)

          args = args[0...-1] if args.last.is_a?(::Prism::KeywordHashNode)
          args.reject { |arg| arg.is_a?(::Prism::BlockArgumentNode) }.map do |arg|
            kind, path = receiver_info(arg, ctx)
            %w[self new].include?(kind) ? [kind, path] : ["unknown", nil]
          end
        end

        # The receiver as a chain of calls from something typed:
        # `client.auth_code` is `auth_code` applied to `client` applied to self.
        def receiver_chain(receiver, ctx)
          calls = []
          node = receiver
          while node.is_a?(::Prism::CallNode) && calls.size < MAX_CHAIN
            calls.unshift(node.name.to_s)
            kind, path = receiver_info(node.receiver, ctx)
            return Impact::ReceiverChain.new(kind: kind, path: path&.to_s, calls: calls) if %w[self const new ivar].include?(kind)

            node = node.receiver
            node = node.body.body.first if single_parenthesized?(node)
          end
          nil
        end

        # An instance variable only ever assigned `Const.new` is typed as that constant.
        def settle(call)
          return call unless call.receiver_kind == "ivar"

          types = @ivars[[call.self_scope, call.self_singleton, call.receiver_path]]
          path = types.first if types.size == 1 && types.first != :unknown
          return call.with(receiver_kind: "unknown", receiver_path: nil) unless path

          call.with(receiver_kind: "new", receiver_path: path, target: "#{path.delete_prefix("::")}##{call.name}")
        end

        # A splat that binds a name instead of expanding a value.
        def target?(node)
          node.type.end_with?("_target_node")
        end

        def single_parenthesized?(node)
          node.is_a?(::Prism::ParenthesesNode) && node.body.is_a?(::Prism::StatementsNode) &&
            node.body.body.size == 1
        end

        def constructed_constant(node)
          node.receiver.slice if node.is_a?(::Prism::CallNode) && node.name == :new && constant?(node.receiver)
        end

        def qualifier(receiver)
          receiver.slice.strip if receiver && !receiver.is_a?(::Prism::SelfNode)
        end

        # A constant path made only of constants (`A`, `A::B`, `::A`).
        def constant?(node)
          case node
          when ::Prism::ConstantReadNode then true
          when ::Prism::ConstantPathNode then node.parent.nil? || constant?(node.parent)
          else false
          end
        end

        def constant_text(node)
          node.slice if constant?(node)
        end

        def qualify(path, ctx)
          return path.delete_prefix("::") if path.start_with?("::") || ctx.nesting.empty?

          "#{ctx.nesting.last}::#{path}"
        end

        def method_id(scope, name, singleton)
          return name.to_s if scope.to_s.empty?

          "#{scope}#{singleton ? "." : "#"}#{name}"
        end

        def arguments(node)
          Array(node.arguments&.arguments)
        end

        def literals(args)
          args.filter_map do |arg|
            arg.unescaped if arg.is_a?(::Prism::SymbolNode) || arg.is_a?(::Prism::StringNode)
          end
        end

        def parameter_names(node)
          return [] unless node

          names = (node.respond_to?(:name) && node.name) ? [node.name] : []
          names + node.compact_child_nodes.flat_map { |child| parameter_names(child) }
        end

        def add_symbol(node:, parameters:, signature: nil, alias_of: nil, **fields)
          record = Impact::SymbolRecord.new(
            parameters: parameters, signature: signature || (parameters ? parameters.to_s : "(?)"),
            alias_of: alias_of, file: @file, line: node.location.start_line, **fields
          )
          @symbols << record
          record
        end

        def fingerprint(node)
          return "empty" unless node

          digest = TreeHaver::Backends::Prism::Node.new(node, @source).canonical_ast_fingerprint
          (@frozen_strings && frozen_literal?(node)) ? "#{digest}:frozen" : digest
        end

        # Whether the magic comment freezes a string in this code.
        # Interpolated strings stay mutable.
        def frozen_literal?(node)
          case node
          when ::Prism::StringNode then true
          when ::Prism::InterpolatedStringNode
            node.parts.all?(::Prism::StringNode) ||
              node.parts.any? { |part| !part.is_a?(::Prism::StringNode) && frozen_literal?(part) }
          else node.compact_child_nodes.any? { |child| frozen_literal?(child) }
          end
        end

        def callable_fingerprint(parameters, body)
          return fingerprint(body) unless parameters

          references = parameter_names(body)
          # Block capture changes a local read into a method call when removed.
          block = parameters.block&.name
          bindings_for_block = (block && references.include?(block)) ? ["&#{block}"] : []
          # Positional parameters bind by position: record where each name the
          # body mentions sits, so swapping two parameters is a change.
          positional = parameters.requireds + parameters.optionals + [parameters.rest].compact + parameters.posts
          bindings = positional.each_with_index.filter_map do |param, index|
            if param.is_a?(::Prism::MultiTargetNode)
              "#{index}:#{fingerprint(param)}"
            elsif param.respond_to?(:name) && param.name && references.include?(param.name)
              "#{index}:#{param.name}"
            end
          end
          ([fingerprint(body)] + bindings_for_block + bindings).join(":")
        end

        def signature_for(parameters, body)
          return Impact::CallableSignature.arity unless parameters

          # Only elide unused, inert literals. Other defaults execute even
          # when the body never reads the binding.
          references = parameter_names(body) + parameters.compact_child_nodes.flat_map do |param|
            param.respond_to?(:value) ? parameter_names(param.value) : []
          end
          # `binding` and `eval` can read any local by name.
          reflective = references.intersect?(%i[binding eval instance_eval local_variable_get local_variables])
          defaults = {}
          (parameters.optionals + parameters.keywords).each_with_index do |param, index|
            next unless param.respond_to?(:value)

            value = param.value
            inert = %i[integer_node float_node true_node false_node nil_node symbol_node string_node].include?(value.type)
            next if inert && !reflective && !references.include?(param.name)

            key = param.is_a?(::Prism::OptionalKeywordParameterNode) ? param.name.to_s : index
            defaults[key] = (inert ? "" : "#{index}:") + fingerprint(value)
          end
          forwarding = parameters.keyword_rest.is_a?(::Prism::ForwardingParameterNode)
          keywords = parameters.keywords
          Impact::CallableSignature.new(
            required: parameters.requireds.size + parameters.posts.size,
            optional: parameters.optionals.size,
            rest: forwarding || !parameters.rest.nil?,
            required_keywords: keywords.grep(::Prism::RequiredKeywordParameterNode).map { |key| key.name.to_s }.sort,
            optional_keywords: keywords.grep(::Prism::OptionalKeywordParameterNode).map { |key| key.name.to_s }.sort,
            keyword_rest: forwarding || parameters.keyword_rest.is_a?(::Prism::KeywordRestParameterNode),
            defaults: defaults, reject_keywords: parameters.keyword_rest.is_a?(::Prism::NoKeywordsParameterNode)
          )
        end

        def shape(args)
          return if args.any? { |arg| arg.is_a?(::Prism::SplatNode) || arg.is_a?(::Prism::ForwardingArgumentsNode) }

          keywords = args.last if args.last.is_a?(::Prism::KeywordHashNode)
          pairs = Array(keywords&.elements)
          return unless pairs.all? { |pair| pair.is_a?(::Prism::AssocNode) && pair.key.is_a?(::Prism::SymbolNode) }

          Impact::CallShape.new(positional: args.size - (keywords ? 1 : 0), keywords: pairs.map { |pair| pair.key.unescaped })
        end
      end
    end
  end
end
