# frozen_string_literal: true

require "digest"

module Ast
  module Merge
    # Language-agnostic symbol-level impact analysis over SM-extracted FileFacts.
    #
    # Family gems (e.g. prism-merge) extract FileFacts: declared symbols, declared
    # scopes (classes and modules with their ancestry), call sites and dynamic
    # escapes. This module owns constant and method resolution, symbol diffing,
    # call-graph propagation, consumer call-site matching and verdict
    # classification.
    #
    # The JSON shape produced by {Report#to_h} is shared with the Rust
    # implementation in `ast-merge::impact`.
    module Impact
      EXIT_CODES = {
        safe: 0,
        behavioral: 1,
        breaking: 2,
        unknown: 3
      }.freeze

      BREAKING_KINDS = %i[removed signature_changed visibility_restricted].freeze
      METHOD_KINDS = %w[method singleton_method].freeze
      # Built-in queries that observe a class's ancestors rather than call into them.
      ANCESTRY_QUERIES = %w[
        is_a? kind_of? === < <= > >= <=> ancestors superclass include? included_modules subclasses
      ].freeze
      # Built-in queries that observe which methods and constants a class has.
      TABLE_QUERIES = %w[
        const_defined? constants const_get
        respond_to? method_defined? public_method_defined? private_method_defined? protected_method_defined?
        instance_methods public_instance_methods private_instance_methods methods public_methods
        private_methods singleton_methods instance_method public_instance_method method public_method
      ].freeze
      SCOPE_KINDS = %w[class module].freeze
      # Unreached scopes named in one uncertainty before the rest are counted.
      UNREACHED_SHOWN = 5
      # Methods Ruby and its core library call on their own: conversions,
      # comparison, hashing, iteration, copying and serialization.
      PROTOCOL_METHODS = %w[
        to_s inspect to_str to_a to_ary to_h to_hash to_proc to_i to_int to_f to_sym to_json as_json
        == != eql? equal? hash <=> === =~ ! each coerce
        initialize_copy initialize_dup initialize_clone marshal_dump marshal_load encode_with init_with
        deconstruct deconstruct_keys
      ].freeze
      # Built-ins that never call back into the receiver. Mixing in and
      # `class_eval` run a hook or a block, which are modelled on their own.
      INERT_QUERIES = %w[
        include extend prepend class_eval module_eval class_exec module_exec
        nil? class frozen? object_id __id__ equal? instance_of? is_a? kind_of? respond_to? singleton_class
        instance_variable_get instance_variable_set instance_variable_defined? instance_variables
        method public_method methods public_methods
      ].freeze
      # Methods every object has. A bare call to one is never matched to a
      # dependency method by name alone.
      CORE_CALLS = (INERT_QUERIES + %w[
        raise fail puts print p pp warn require require_relative load format sprintf printf putc gets open
        loop lambda proc catch throw sleep rand srand exit exit! abort at_exit binding block_given? caller
        system exec fork spawn trap select test freeze dup clone tap then yield_self itself send __send__
        public_send inspect to_s hash display instance_exec instance_eval define_method
        attr_reader attr_writer attr_accessor private public protected
        Integer Float String Array Hash Rational Complex
      ]).freeze
      # Besides operators and `to_*` conversions: see `common_name?`.
      COMMON_NAMES = %w[inspect hash eql? equal? coerce].freeze
      # Classes and modules Ruby and its standard library define. A dependency
      # that names one reopens it; it does not own it.
      CORE_CONSTANTS = %w[
        Object BasicObject Kernel Module Class Comparable Enumerable Enumerator String Symbol Integer
        Float Numeric Rational Complex BigDecimal Array Hash Range Struct Set Proc
        Method UnboundMethod NilClass TrueClass FalseClass Exception StandardError RuntimeError ArgumentError Time Date
        DateTime Regexp MatchData IO File Dir Process Signal Thread Mutex Queue
        Fiber Random Math GC ObjectSpace Marshal Encoding OpenStruct Pathname URI Data
        Binding Warning
      ].freeze
      # Dynamic escapes that dispatch a method by name, or fetch one to call.
      # How many of the consumer's ways into one hidden reach a note names.
      REACH_SHOWN = 3
      SEND_KINDS = %w[send public_send __send__ method public_method instance_method public_instance_method].freeze
      # Hooks Ruby runs when a class is subclassed or a module mixed in.
      HOOK_METHODS = %w[inherited included extended prepended].freeze
      MIXIN_LISTS = {"include" => :includes, "extend" => :extends, "prepend" => :prepends}.freeze
      MIXIN_HOOKS = {includes: "included", extends: "extended", prepends: "prepended"}.freeze
      # Every object answers to methods a dependency adds to these.
      CORE_ROOTS = %w[Object Kernel BasicObject].freeze
      # The checks a dependency the consumer never touches cannot fail.
      UNTOUCHED = %i[load_time_unreached requires_changed unresolved_receiver dynamic_dispatch].freeze
      # The hooks Ruby falls back to for a name no method has, with the call
      # each answers (nil: any call).
      FALLBACKS = {"method_missing" => nil, "respond_to_missing?" => "respond_to?"}.freeze
      # Methods Ruby calls itself, by a protocol of the language: a change to
      # one can be met by code that never writes its name.
      IMPLICIT_NAMES = (HOOK_METHODS + %w[
        initialize initialize_copy initialize_dup initialize_clone new allocate dup clone freeze
        each succ call hash eql? equal? coerce inspect write
        method_missing respond_to? respond_to_missing? const_missing method_added singleton_method_added
        to_s to_str to_a to_ary to_h to_hash to_proc to_sym to_int to_io to_path to_enum
        exception message full_message detailed_message backtrace marshal_dump marshal_load _dump _load
        require require_relative load autoload
      ]).freeze
      # Core mixins of the classes literals belong to.
      CORE_ANCESTORS = {
        "String" => %w[Comparable], "Symbol" => %w[Comparable], "Integer" => %w[Numeric Comparable],
        "Float" => %w[Numeric Comparable], "Rational" => %w[Numeric Comparable], "Complex" => %w[Numeric],
        "Array" => %w[Enumerable], "Hash" => %w[Enumerable], "Range" => %w[Enumerable]
      }.freeze
      # Suffix on the fingerprint of a protected method.
      PROTECTED = ":protected"
      # Id of the scope that holds a file's top-level statements.
      MAIN = "<main>"

      # Positional count and keyword names supplied at a call site.
      CallShape = Data.define(:positional, :keywords) do
        def to_h
          {positional: positional, keywords: keywords}
        end
      end

      # Arity model of a callable. `to_s` is the canonical signature string.
      CallableSignature = Data.define(
        :required, :optional, :rest, :required_keywords, :optional_keywords, :keyword_rest, :reject_keywords, :defaults
      ) do
        def self.arity(required = 0, optional = 0)
          new(required, optional, false, [], [], false)
        end

        # `reject_keywords` is a `**nil` parameter: no keyword is accepted.
        def initialize(required:, optional:, rest:, required_keywords:, optional_keywords:, keyword_rest:,
          reject_keywords: false, defaults: {})
          super
        end

        # Integer keys are optional positional slots, strings are keyword names.
        def evaluated_defaults(shape)
          return defaults unless shape

          supplied = shape.positional
          supplied += 1 if shape.keywords.any? && required_keywords.empty? && optional_keywords.empty? && !keyword_rest
          defaults.reject do |key, _|
            key.is_a?(Integer) ? supplied > required + key : shape.keywords.include?(key)
          end
        end

        def captures(shape)
          return [] unless keyword_rest
          return required_keywords + optional_keywords unless shape

          shape.keywords - required_keywords - optional_keywords
        end

        def accepts?(shape)
          return false if reject_keywords && shape.keywords.any?

          positional = shape.positional
          keys = shape.keywords
          if keys.any? && required_keywords.empty? && optional_keywords.empty? && !keyword_rest
            # Keywords passed to a method without keyword parameters become one positional hash.
            positional += 1
            keys = []
          end
          return false if positional < required
          return false if !rest && positional > required + optional
          return false unless (required_keywords - keys).empty?

          keyword_rest || (keys - required_keywords - optional_keywords).empty?
        end

        # Whether every call `other` accepts is accepted here too: true,
        # false, or nil when that cannot be shown. A method that takes
        # positional arguments may have been handed keywords as a hash, so
        # giving it keyword parameters is not shown to be safe.
        def covers?(other)
          return false if reject_keywords && !other.reject_keywords
          return false if required > other.required
          return false if !rest && (other.rest || required + optional < other.required + other.optional)
          return false unless (required_keywords - other.required_keywords).empty?

          names = required_keywords + optional_keywords
          known = other.required_keywords + other.optional_keywords
          if known.empty? && !other.keyword_rest
            return true if (names.empty? && !keyword_rest) || (!other.rest && other.required + other.optional == 0)

            return
          end
          keyword_rest || (!other.keyword_rest && (known - names).empty?)
        end

        def to_s
          parts = Array.new(required, "_") + Array.new(optional, "_=?")
          parts << "*" if rest
          parts.concat(required_keywords.sort.map { |key| "#{key}:" })
          parts.concat(optional_keywords.sort.map { |key| "#{key}:?" })
          parts << "**nil" if reject_keywords
          parts << "**" if keyword_rest && !reject_keywords
          "(#{parts.join(", ")})"
        end
      end

      # A declared method, constant or alias.
      #
      # `owner` is the id of the enclosing scope ("" at the top level),
      # `singleton` tells class-level from instance-level methods, `parameters`
      # is nil when the arity is not statically known and `alias_of` names the
      # method this symbol forwards to within the same scope.
      SymbolRecord = Data.define(
        :id, :name, :kind, :owner, :singleton, :signature, :parameters,
        :body_fingerprint, :exported, :file, :line, :alias_of
      )

      # A class or module declaration. Ancestry entries are unresolved constant
      # paths; `nesting` is the lexical nesting outside the declaration.
      #
      # `body_fingerprint` covers the statements of the body that run at load
      # time and are not declarations (nil when there are none). The scope
      # `<main>` holds a file's top-level statements.
      ScopeRecord = Data.define(
        :id, :kind, :superclass, :includes, :extends, :prepends, :nesting, :file, :line, :body_fingerprint
      ) do
        def initialize(body_fingerprint: nil, **fields)
          super
        end
      end

      # A call or constant reference.
      #
      # dispatch: "method", "constant" or "super".
      # receiver_kind (method dispatch): "const", "new", "self", "literal" or "unknown".
      # owner: id of the enclosing method, when there is one.
      # The receiver of a call, when it is itself a chain of calls:
      # `client.auth_code` in `client.auth_code.get_token`. `kind` and `path`
      # describe what the chain starts from (`self`, `const` or `new`, as in
      # {CallSite}); `calls` are the methods applied to it, in order.
      ReceiverChain = Data.define(:kind, :path, :calls)

      # chain: the receiver as a {ReceiverChain}, when its type is not known
      #   from the call alone. An instance variable is a chain of kind `ivar`
      #   with its name as `path`.
      # arg_types: for a call to `new`, `[kind, path]` of each positional
      #   argument (`self`, `new`, or anything else), nil when not countable.
      CallSite = Data.define(
        :name, :qualifier, :file, :line, :offset, :target, :arguments, :dispatch,
        :receiver_kind, :receiver_path, :nesting, :owner, :self_scope, :self_singleton, :in_block, :bypass_visibility,
        :member_name, :chain, :arg_types
      ) do
        def initialize(bypass_visibility: false, member_name: nil, chain: nil, arg_types: nil, **fields)
          super(**fields, bypass_visibility: bypass_visibility, member_name: member_name, chain: chain, arg_types: arg_types)
        end

        def to_h
          {
            name: name,
            qualifier: qualifier,
            file: file,
            line: line,
            offset: offset,
            target: target,
            arguments: arguments&.to_h
          }
        end
      end

      # A construct the static model cannot follow. `call` carries the receiver
      # of the dynamic call, `owner` the enclosing method and `scope` the
      # enclosing class or module.
      DynamicEscape = Data.define(:kind, :file, :line, :snippet, :owner, :scope, :call) do
        def to_h
          {kind: kind, file: file, line: line, snippet: snippet}
        end
      end

      # A mixin applied outside the body of the class or module that receives
      # it. `target` and `path` are unresolved constant paths, looked up from
      # `nesting`; `kind` is `include`, `extend` or `prepend`.
      #
      # Without `hook`, `target` itself gains the mixin: `Target.extend(Mod)`
      # or `Target.class_eval { extend Mod }`. With `hook` (`included`,
      # `extended` or `prepended`), `target` is a module whose hook applies
      # the mixin to whatever mixes `target` in.
      MixinRecord = Data.define(:target, :nesting, :kind, :path, :hook) do
        def initialize(hook: nil, **fields)
          super
        end
      end

      # A method that always returns a new instance of one class: its body
      # ends in `Const.new(...)`, possibly memoized. `path` is an unresolved
      # constant path, looked up from `nesting`.
      ReturnRecord = Data.define(:symbol, :path, :nesting)

      # An assignment to an instance variable of `scope` (`singleton` when it
      # belongs to the class itself). `kind` is `new` for `Const.new(...)`
      # (`path`, looked up from `nesting`), `param` for a positional parameter
      # of `initialize` that the method never reassigns (`position`), and
      # `unknown` for anything else, including an attribute writer.
      IvarRecord = Data.define(:scope, :singleton, :name, :kind, :path, :position, :nesting)

      # A `require` or `require_relative` of a literal path. `path` is as
      # written; a relative one is resolved against the requiring file.
      RequireRecord = Data.define(:path, :relative)

      # An `autoload` of a literal path. `const` is the full name of the
      # constant whose first use loads `path`.
      AutoloadRecord = Data.define(:const, :path)

      # What a comment says about the class, module, method or constant `id`
      # declared under it: "private" (`@api private`, `@private`, `:nodoc:`)
      # or "deprecated" (`@deprecated`).
      TagRecord = Data.define(:id, :tag)

      # dynamic_loads: what loads a file by a name the model cannot read, as
      #   `"<what> at <file>:<line>"`.
      # global_reads, global_writes: the global variables the file reads and
      #   assigns, by name.
      # tags: what comments say about the file's declarations.
      FileFacts = Data.define(
        :file, :language, :symbols, :calls, :dynamic_escapes, :parse_errors, :scopes, :mixins, :returns, :ivars, :requires,
        :autoloads, :dynamic_loads, :global_reads, :global_writes, :tags
      ) do
        def initialize(
          mixins: [], returns: [], ivars: [], requires: [], autoloads: [], dynamic_loads: [], global_reads: [],
          global_writes: [], tags: [], **fields
        )
          super
        end
      end

      # via: the changed symbol this one reaches, when the change is (also)
      #   in something it calls.
      # replaces: the symbol the call resolved to before the upgrade, when it
      #   now resolves to `symbol_id` instead.
      SymbolChange = Data.define(
        :symbol_id, :name, :kind, :file, :before_signature, :after_signature, :via, :replaces
      ) do
        def initialize(symbol_id:, name:, kind:, file:, before_signature:, after_signature:, via: nil, replaces: nil)
          super
        end

        def breaking?
          BREAKING_KINDS.include?(kind)
        end

        def to_h
          {
            symbol_id: symbol_id,
            name: name,
            kind: kind.to_s,
            file: file,
            before_signature: before_signature,
            after_signature: after_signature,
            via: via,
            replaces: replaces
          }
        end
      end

      # How a bare call is matched when only its name ties it to a dependency method.
      NAME_MATCH = "name"

      AffectedCall = Data.define(:call, :change, :matched_by) do
        def to_h
          {call: call.to_h, change: change.to_h, matched_by: matched_by}
        end
      end

      # What a finding means for the consumer, most urgent first.
      #
      # breaks: a call that will fail or bind differently after the upgrade.
      # changed: a call whose behaviour may differ.
      # unchecked: something the model could not follow, so it proves nothing.
      # ruled_out: a danger the analysis looked for and did not find.
      LEVELS = %i[breaks changed unchecked ruled_out].freeze

      # The dangers the analysis cannot rule in, only out. Each names what is
      # known when nothing of the kind was found.
      CHECKS = {
        load_time_reached: "No class or file the consumer reaches changed the code it runs at load time",
        load_time_required: "No other file the consumer requires changed the code it runs at load time",
        load_time_unreached: "No other class or file changed the code it runs at load time",
        requires_changed: "No dependency file changed which outside libraries it requires",
        unresolved_receiver: "No call on a receiver of unknown type could be a call to a changed method",
        unresolved_arguments: "Every call to a re-signatured method passes arguments the model can count",
        hidden_reach: "No method the consumer calls hands off to changed code through a call the model cannot follow",
        dynamic_definition: "No method the consumer calls is generated at load time",
        dynamic_dispatch: "No dynamic dispatch in the consumer can reach the dependency"
      }.freeze

      # One line of the report.
      #
      # check: the kind of change (`breaks`, `changed`) or the key in CHECKS.
      # subject: the dependency symbol concerned, when there is one.
      # sites: consumer locations, `{file:, line:}`.
      Finding = Data.define(:level, :check, :subject, :message, :sites) do
        def to_h
          {level: level.to_s, check: check.to_s, subject: subject, message: message, sites: sites}
        end
      end

      # `verdict` is the worst thing found among the calls the model resolved.
      # `strict_verdict` is UNKNOWN whenever anything could not be checked.
      Report = Data.define(
        :verdict, :summary, :changed_symbols, :affected_calls, :dynamic_escapes, :parse_errors, :uncertainties,
        :strict_verdict, :findings
      ) do
        # @param strict [Boolean] treat anything unchecked as UNKNOWN
        def exit_code(strict: false)
          EXIT_CODES.fetch(strict ? strict_verdict : verdict, 3)
        end

        def coverage
          uncertainties.empty? ? "complete_within_model" : "partial"
        end

        def to_h
          {
            verdict: verdict.to_s.upcase,
            strict_verdict: strict_verdict.to_s.upcase,
            summary: summary,
            coverage: coverage,
            findings: findings.map(&:to_h),
            uncertainties: uncertainties,
            changed_symbols: changed_symbols.map(&:to_h),
            affected_calls: affected_calls.map(&:to_h),
            dynamic_escapes: dynamic_escapes.map(&:to_h),
            parse_errors: parse_errors
          }
        end
      end

      # One change to the public API. `kind` names the change, `symbol`
      # is the id of what changed (a file path for the file kinds), `before`
      # and `after` its signature, value or ancestors where that applies.
      ApiFact = Data.define(:kind, :symbol, :symbol_kind, :file, :line, :before, :after, :detail) do
        def to_h
          {kind: kind, symbol: symbol, symbol_kind: symbol_kind, file: file, line: line, before: before, after: after, detail: detail}
        end
      end

      ApiReport = Data.define(:language, :facts, :parse_errors) do
        def summary
          return "Not analyzed: #{parse_errors.size} parse error(s)." if parse_errors.any?
          return "No public API changes." if facts.empty?

          counts = facts.map(&:kind).tally.sort.map { |kind, count| "#{count} #{kind}" }.join(", ")
          "#{facts.size} public API change(s): #{counts}."
        end

        def to_h
          {mode: "api", language: language, summary: summary, facts: facts.map(&:to_h), parse_errors: parse_errors}
        end
      end

      # One version of the dependency overlaid with the consumer: merged
      # scopes, merged symbols, constant resolution and method lookup.
      class World
        Scope = Struct.new(:id, :kind, :origins, :superclasses, :includes, :extends, :prepends, :file, :line, :bodies)
        Entry = Struct.new(:record, :origin) do
          def id
            record.id
          end
        end

        def initialize(dependency, consumer)
          @scopes = {}
          @symbols = {}
          @ancestors = {}
          @effective = {}
          @protocols = {}
          @returns = {}
          @ivar_writes = {}
          @ivar_types = {}
          @constructions = []
          add_facts(dependency, :dependency)
          add_facts(consumer, :consumer)
          apply_mixins(dependency + consumer)
          add_scope_symbols
        end

        def dependency_symbols
          @dependency_symbols ||= @symbols.select { |_id, entry| entry.origin == :dependency }
            .transform_values { |entry| Entry.new(effective(entry), :dependency) }
        end

        def symbol(id)
          @symbols[id]
        end

        def scope_ids
          @scopes.keys
        end

        # Fingerprint of the load-time statements of a dependency scope.
        def scope_body(id)
          bodies = @scopes[id]&.bodies
          bodies.sort.join("|") if bodies&.any?
        end

        # @return [String, nil] "class" or "module"
        def scope_kind(id)
          @scopes[id]&.kind
        end

        # The record that answers for `id`: its own, or the one its scope
        # inherits, renamed to `id`. Nil when the scope does not exist. A
        # class with no `initialize` of its own takes the one of `Object`,
        # or one of unknown arity when an ancestor is not modelled.
        #
        # @return [SymbolRecord, nil]
        def answering(id)
          own = dependency_symbols[id]
          return own.record if own

          at = id.index(/[#.]/)
          owner = at ? id[0...at] : id.rpartition("::").first
          return unless @scopes.key?(owner)

          unless at
            found = dependency_symbols[lookup_const("::#{id}", [])]
            return found&.record&.with(id: id, owner: owner)
          end
          name = id[(at + 1)..]
          singleton = id[at] == "."
          found = singleton ? singleton_method(owner, name) : instance_method(owner, name)
          return dependency_symbols.fetch(found.id, found).record.with(id: id, owner: owner, singleton: singleton) if found
          return unless id[at..] == "#initialize" && scope_kind(owner) == "class"

          scope = @scopes[owner]
          parameters = CallableSignature.arity if ancestors(owner).all? { |ancestor| @scopes.key?(ancestor) }
          SymbolRecord.new(
            id: id, name: name, kind: "method", owner: owner, singleton: false, signature: parameters ? parameters.to_s : "(?)",
            parameters: parameters, body_fingerprint: "", exported: false, file: scope.file, line: scope.line, alias_of: nil
          )
        end

        # Singleton methods from extended modules are inherited by subclasses.
        def lineage(id)
          list = ancestors(id).dup
          seen = Set.new
          while (scope = @scopes[id]) && seen.add?(id)
            scope.extends.each { |ref| list.concat(ancestors(resolve_const(*ref))) }
            parent = scope.superclasses.last
            id = parent && resolve_const(*parent)
          end
          list
        end

        # Compare by full id first. Moving an override to a parent is
        # observable through instance_methods(false).
        def changed_members(other)
          changes = {}
          @symbols.each_value do |entry|
            record = entry.record
            peer = other.symbol(entry.id)&.record
            next if peer && record.exported == peer.exported &&
              record.body_fingerprint.end_with?(PROTECTED) == peer.body_fingerprint.end_with?(PROTECTED)

            (changes[record.owner] ||= []) << record
          end
          changes
        end

        # Constant lookup as Ruby does it: lexical scopes first, then the
        # ancestors of the innermost one, and ancestors again for each
        # further `::` segment.
        def lookup_const(path, nesting)
          id = resolve_const(path, nesting)
          nesting = [] if path.start_with?("::")

          head, *rest = path.delete_prefix("::").split("::")
          inherited = ->(scope, name) { ancestors(scope).map { |ancestor| "#{ancestor}::#{name}" }.find { |c| known_const?(c) } }
          current = nesting.reverse.find { |namespace| known_const?("#{namespace}::#{head}") }&.then { |ns| "#{ns}::#{head}" }
          current ||= inherited.call(nesting.last, head) if nesting.last
          current ||= head if known_const?(head)
          return id unless current

          rest.each do |name|
            direct = "#{current}::#{name}"
            current = known_const?(direct) ? direct : (inherited.call(current, name) || direct)
          end
          current
        end

        def dependency_scope?(id)
          @scopes[id]&.origins&.include?(:dependency) || @symbols[id]&.origin == :dependency
        end

        # Resolve a constant path against a lexical nesting (innermost last).
        def resolve_const(path, nesting)
          return path.delete_prefix("::") if path.start_with?("::")

          head, rest = path.split("::", 2)
          nesting.reverse_each do |namespace|
            candidate = "#{namespace}::#{head}"
            return [candidate, rest].compact.join("::") if known_const?(candidate)
          end
          path
        end

        # Method resolution order for instance methods of `id`.
        def ancestors(id, stack = [])
          return @ancestors[id] if @ancestors.key?(id)
          return [id] if stack.include?(id)

          scope = @scopes[id]
          return [id] unless scope

          inner = stack + [id]
          expand = lambda do |refs|
            refs.reverse.flat_map { |path, nesting| ancestors(resolve_const(path, nesting), inner) }
          end
          list = expand.call(scope.prepends)
          list << id
          list.concat(expand.call(scope.includes))
          parent = scope.superclasses.last
          list.concat(ancestors(resolve_const(*parent), inner)) if parent
          list.uniq!
          @ancestors[id] = list if stack.empty?
          list
        end

        # Scopes that inherit from or mix in `id`.
        def descendants(id)
          @descendants ||= @scopes.each_key.with_object(Hash.new { |map, key| map[key] = [] }) do |scope_id, map|
            ancestors(scope_id).each { |ancestor| map[ancestor] << scope_id unless ancestor == scope_id }
          end
          @descendants.fetch(id, [])
        end

        def instance_method(scope_id, name, after: nil)
          declared_method(scope_id, name, after: after) ||
            core_method(CORE_ANCESTORS.fetch(scope_id, []) + CORE_ROOTS, name)
        end

        def singleton_method(scope_id, name, after: nil)
          current = scope_id
          seen = Set.new
          while current && seen.add?(current)
            entry = @symbols["#{current}.#{name}"] unless current == after
            return entry if entry

            scope = @scopes[current]
            break unless scope

            scope.extends.reverse_each do |path, nesting|
              entry = declared_method(resolve_const(path, nesting), name)
              return entry if entry
            end
            parent = scope.superclasses.last
            current = parent && resolve_const(*parent)
          end
          core_method(%w[Class Module] + CORE_ROOTS, name)
        end

        # Resolve a call site to `[entry, matched_by, receiver_scope]`.
        def resolve(call)
          case call.dispatch
          when "constant"
            id = lookup_const(call.receiver_path, call.nesting)
            [@symbols[id], "constant", id]
          when "super"
            return [nil, "super", nil] unless call.self_scope

            [lookup(call.self_scope, call.name, call.self_singleton, after: call.self_scope), "super", call.self_scope]
          else
            resolve_method(call)
          end
        end

        # What a Ruby lookup falls back to when the named member is missing:
        # `respond_to_missing?`, `const_missing`, or a top-level constant.
        def fallback(call)
          entry, _, scope = resolve(call)
          return if entry

          if call.dispatch == "constant"
            return if known_const?(scope)

            prefix = call.receiver_path.rpartition("::").first
            owner = prefix.empty? ? call.nesting.last : lookup_const(prefix, call.nesting)
            return owner && singleton_method(owner, "const_missing")
          end
          return unless call.dispatch == "method" && scope && %w[const new self].include?(call.receiver_kind)

          singleton = call.receiver_kind == "const" || (call.receiver_kind == "self" && call.self_singleton)
          member = call.member_name
          case call.name
          when "respond_to?", "method", "public_method"
            found = member && lookup(scope, member, singleton)
            return if found && (found.record.exported || call.name == "method")

            lookup(scope, "respond_to_missing?", singleton)
          when "const_get", "const_defined?"
            return unless singleton

            if member
              return if known_const?(lookup_const("::#{scope}::#{member}", []))
              return @symbols[member] if known_const?(member)
            end
            # A literal const_get on a constant is also recorded as a constant
            # reference, which reaches const_missing itself.
            recorded = member && call.receiver_kind == "const"
            singleton_method(scope, "const_missing") unless call.name == "const_defined?" || recorded
          end
        end

        # The class a chained receiver is an instance of, when every method in
        # the chain is known to return a new instance of one modelled class.
        #
        # @return [String, nil] scope id
        def chain_type(call)
          chain = call.chain
          return unless chain

          scope, singleton = case chain.kind
          when "const" then [lookup_const(chain.path, call.nesting), true]
          when "new" then [lookup_const(chain.path, call.nesting), false]
          when "self" then [call.self_scope, call.self_singleton]
          when "ivar" then [ivar_type(call.self_scope, call.self_singleton, chain.path), false]
          end
          # Outside any class, a bare call is a call to a top-level method.
          toplevel = chain.kind == "self" && scope.nil?
          chain.calls.each do |name|
            entry = if toplevel
              toplevel(name)
            elsif scope && @scopes.key?(scope)
              lookup(scope, name, singleton)
            end
            scope = entry && return_type(entry.id)
            return nil unless scope

            singleton = false
            toplevel = false
          end
          scope
        end

        # Every dependency symbol a call may dispatch to, including overrides
        # in descendants when the receiver is `self`.
        def targets(call)
          entry, = resolve(call)
          found = [entry, fallback(call)].compact
          # A call on a constant also depends on the constant's own value.
          # Ancestry changes are tracked on their own, so a hook call does not
          # depend on which class it is sent to.
          if call.dispatch == "method" && %w[const new].include?(call.receiver_kind) && call.receiver_path &&
              !HOOK_METHODS.include?(call.name)
            constant = @symbols[lookup_const(call.receiver_path, call.nesting)]
            found << constant if constant
          end
          if call.dispatch != "constant" && call.receiver_kind == "self" && call.self_scope
            separator = call.self_singleton ? "." : "#"
            descendants(call.self_scope).each do |scope_id|
              override = @symbols["#{scope_id}#{separator}#{call.name}"]
              found << override if override
            end
          end
          found.uniq(&:id)
        end

        # The class or module a call names: the constant itself, or the
        # receiver of a method call.
        def named_scope(call)
          named = call.dispatch == "constant" ||
            (call.dispatch == "method" && %w[const new].include?(call.receiver_kind) && call.receiver_path)
          return unless named

          id = lookup_const(call.receiver_path, call.nesting)
          id if @scopes.key?(id)
        end

        # Dependency methods Ruby or its core library may call on their own
        # where `call` hands an object to code outside the model, keyed by
        # `[name, singleton]`. `consumed` holds the constructions whose result
        # is only the receiver of another call (see {Impact.consumed}).
        def protocols(call, consumed)
          scope = named_scope(call)
          return {} unless scope

          singleton = call.dispatch == "constant" || call.receiver_kind == "const"
          if call.dispatch == "method" && call.receiver_kind == "const" && call.name == "new"
            return {} if consumed.include?([call.file, call.offset, call.receiver_path])

            singleton = false
          elsif call.dispatch == "method"
            return {} if INERT_QUERIES.include?(call.name) || resolve(call).first
          end
          @protocols[scope] ||= PROTOCOL_METHODS.product([false, true]).each_with_object({}) do |(name, level), found|
            entry = lookup(scope, name, level)
            found[[name, level]] = entry if entry&.origin == :dependency
          end
          @protocols[scope].select { |(_, level), _| level == singleton }
        end

        # The symbol an alias forwards to. `alias_of` is the id the target
        # would have in the alias's own scope; it may be inherited instead.
        def alias_target(record)
          return unless record.alias_of

          target = @symbols[record.alias_of]
          if target.nil? && !record.owner.empty?
            rest = record.alias_of.delete_prefix(record.owner)
            target = lookup(record.owner, rest[1..], rest.start_with?("."))
          end
          target unless target&.id == record.id
        end

        private

        # The modelled class every definition of `id` returns a new instance of.
        def return_type(id)
          types = @returns.fetch(id, []).map { |path, nesting| lookup_const(path, nesting) }.uniq
          types.first if types.size == 1 && @scopes.key?(types.first)
        end

        # The modelled class an instance variable always holds: every
        # assignment in the class, its ancestors and its descendants gives it
        # a new instance of that class, or an `initialize` parameter that every
        # construction fills with one.
        def ivar_type(scope, singleton, name)
          return unless scope

          key = [scope, singleton, name]
          return @ivar_types[key] if @ivar_types.key?(key)

          @ivar_types[key] = nil
          family = singleton ? [scope] : (ancestors(scope) | descendants(scope))
          writes = family.flat_map { |id| @ivar_writes.fetch(id, []) }
            .select { |record| record.name == name && record.singleton == singleton }
          types = writes.map do |record|
            case record.kind
            when "new" then lookup_const(record.path, record.nesting)
            when "param" then param_type(record)
            end
          end.uniq
          @ivar_types[key] = (types.first if types.size == 1 && types.first && @scopes.key?(types.first))
        end

        # The class every construction passes for a parameter of `initialize`.
        # A call to `new` on a receiver the model cannot type counts as a
        # construction when it passes enough arguments.
        def param_type(record)
          initializer = "#{record.scope}#initialize"
          return unless @symbols.key?(initializer)
          # A subclass with its own initialize may pass something else to super.
          return if descendants(record.scope).any? { |id| @symbols.key?("#{id}#initialize") }

          types = @constructions.filter_map do |call|
            built = if call.receiver_kind == "const"
              lookup_const(call.receiver_path, call.nesting)
            elsif call.receiver_kind == "self" && call.self_singleton
              call.self_scope
            end
            if built
              next unless @scopes.key?(built) && instance_method(built, "initialize")&.id == initializer
            elsif call.arg_types && call.arg_types.size <= record.position
              next
            end
            kind, path = call.arg_types&.[](record.position)
            case kind
            when "self" then [call.self_singleton ? nil : call.self_scope]
            when "new" then [lookup_const(path, call.nesting)]
            else [nil]
            end
          end.uniq
          types.first.first if types.size == 1
        end

        def lookup(scope_id, name, singleton, after: nil)
          singleton ? singleton_method(scope_id, name, after: after) : instance_method(scope_id, name, after: after)
        end

        # An instance method found through the declared ancestors of `scope_id`.
        def declared_method(scope_id, name, after: nil)
          chain = ancestors(scope_id)
          chain = chain.drop(chain.index(after) + 1) if after && chain.include?(after)
          chain.each do |ancestor|
            entry = @symbols["#{ancestor}##{name}"]
            return entry if entry
          end
          nil
        end

        # A method the dependency adds to a core class every object inherits from.
        def core_method(roots, name)
          roots.each do |root|
            entry = @symbols["#{root}##{name}"]
            return entry if entry
          end
          nil
        end

        def resolve_method(call)
          case call.receiver_kind
          when "const"
            scope = lookup_const(call.receiver_path, call.nesting)
            entry = singleton_method(scope, call.name)
            return [entry, matched_by(entry, scope), scope] if entry

            entry = instance_method(scope, "initialize") if call.name == "new"
            [entry, "constructor", scope]
          when "new", "literal"
            return [nil, "unresolved", nil] unless call.receiver_path

            scope = lookup_const(call.receiver_path, call.nesting)
            entry = instance_method(scope, call.name)
            [entry, matched_by(entry, scope), scope]
          when "self"
            entry = lookup(call.self_scope, call.name, call.self_singleton) if call.self_scope
            entry ||= toplevel(call.name)
            entry ||= core_method(CORE_ROOTS, call.name) unless call.self_scope
            [entry, matched_by(entry, call.self_scope), call.self_scope]
          else
            [nil, "unresolved", nil]
          end
        end

        def matched_by(entry, scope)
          return "unresolved" unless entry

          (entry.record.owner == scope.to_s) ? "direct" : "inherited"
        end

        def toplevel(name)
          entry = @symbols[name]
          entry if entry && entry.record.owner.empty? && METHOD_KINDS.include?(entry.record.kind)
        end

        def known_const?(id)
          @scopes.key?(id) || @symbols[id]&.record&.kind == "constant"
        end

        def add_facts(files, origin)
          files.each do |facts|
            (facts.scopes || []).each { |scope| add_scope(scope, origin) }
            facts.symbols.each { |record| add_symbol(record, origin) }
            (facts.returns || []).each { |record| (@returns[record.symbol] ||= []) << [record.path, record.nesting] }
            (facts.ivars || []).each { |record| (@ivar_writes[record.scope] ||= []) << record }
            @constructions.concat(facts.calls.select { |call| call.name == "new" && call.dispatch == "method" })
          end
        end

        def add_scope(record, origin)
          scope = @scopes[record.id] ||= Scope.new(record.id, record.kind, Set.new, [], [], [], [], record.file, record.line, [])
          scope.origins << origin
          scope.bodies << record.body_fingerprint if record.body_fingerprint && origin == :dependency
          inner = record.nesting + [record.id]
          scope.superclasses << [record.superclass, record.nesting] if record.superclass
          scope.includes.concat(record.includes.map { |path| [path, inner] })
          scope.extends.concat(record.extends.map { |path| [path, inner] })
          scope.prepends.concat(record.prepends.map { |path| [path, inner] })
        end

        # Mixins applied from outside a class body, then the ones a module's
        # `included`, `extended` or `prepended` hook applies to whatever mixes
        # the module in. A granted mixin is added last, as Ruby does.
        def apply_mixins(files)
          grants = Hash.new { |map, key| map[key] = [] }
          files.flat_map { |facts| facts.mixins || [] }.each do |record|
            owner = resolve_const(record.target, record.nesting)
            list = MIXIN_LISTS.fetch(record.kind)
            ref = [record.path, record.nesting]
            if record.hook
              grants[[owner, record.hook]] << [list, ref]
            elsif (scope = @scopes[owner]) && !scope[list].include?(ref)
              scope[list] << ref
            end
          end
          return if grants.empty?

          loop do
            added = false
            @scopes.each_value do |scope|
              MIXIN_HOOKS.each do |list, hook|
                scope[list].dup.each do |path, nesting|
                  grants.fetch([resolve_const(path, nesting), hook], []).each do |granted, ref|
                    next if scope[granted].include?(ref)

                    scope[granted] << ref
                    added = true
                  end
                end
              end
            end
            break unless added
          end
        end

        # Several declarations of one id within a role are merged: any of them
        # changing changes the merged fingerprint, and a disagreement on arity
        # drops the arity model. Consumer declarations override the dependency.
        def add_symbol(record, origin)
          existing = @symbols[record.id]
          if existing.nil? || existing.origin != origin
            @symbols[record.id] = Entry.new(record, origin)
            return
          end

          prior = existing.record
          same_arity = prior.signature == record.signature
          fingerprints = (prior.body_fingerprint.split("|") + [record.body_fingerprint]).uniq.sort
          existing.record = prior.with(
            signature: same_arity ? prior.signature : "(ambiguous)",
            parameters: same_arity ? prior.parameters : nil,
            body_fingerprint: fingerprints.join("|"),
            exported: prior.exported || record.exported
          )
        end

        def add_scope_symbols
          @scopes.each_value do |scope|
            next unless scope.origins.include?(:dependency)
            next if @symbols.key?(scope.id)

            # Only ancestors outside the model: a change among modelled
            # ancestors shows up as calls resolving to different symbols.
            outside = lambda do |refs|
              refs.map { |path, nesting| resolve_const(path, nesting) }.reject { |id| @scopes.key?(id) }
            end
            ancestry = [
              *scope.bodies.sort,
              outside.call(scope.superclasses.last(1)).join,
              *%i[includes extends prepends].map { |kind| outside.call(scope.public_send(kind)).uniq.join(",") }
            ].join(";")
            @symbols[scope.id] = Entry.new(
              SymbolRecord.new(
                id: scope.id, name: scope.id.split("::").last, kind: scope.kind,
                owner: scope.id.rpartition("::").first, singleton: false, signature: "",
                parameters: nil, body_fingerprint: Digest::SHA256.hexdigest(ancestry),
                exported: true, file: scope.file, line: scope.line, alias_of: nil
              ),
              :dependency
            )
          end
        end

        # An alias takes the arity and body of whatever it forwards to.
        def effective(entry, seen = [])
          record = entry.record
          return record unless record.alias_of
          return @effective[record.id] if @effective.key?(record.id)
          return record if seen.include?(record.id)

          target = alias_target(record)
          resolved = if target
            source = effective(target, seen + [record.id])
            record.with(signature: source.signature, parameters: source.parameters, body_fingerprint: source.body_fingerprint)
          else
            record.with(body_fingerprint: "unresolved-alias:#{record.alias_of}")
          end
          @effective[record.id] = resolved
        end
      end

      # Runs one comparison. Internal; use {Impact.analyze}.
      class Analysis
        attr_reader :changes

        def initialize(before, after, consumer)
          @before = before
          @after = after
          @consumer = consumer
          @changes = {}
          @uncertainties = []
          @affected = []
          @errors = []
          @callers = Hash.new { |map, key| map[key] = Set.new }
          @suspects = {}
          @reach = {}
          @generated = {}
          @checks = {}
          # Load-time changes the consumer runs, and those it provably does not: `[message, check]`.
          @load_changes = []
          @ruled = []
          @comparable = true
        end

        def report
          @comparable = comparable?
          if @comparable
            compare
            note_load_time
            match_consumer_calls
            note_fallbacks
            check_consumer_escapes
            rule_out_untouched
          end
          fold_reach
          fold_generated
          build_report
        end

        # @param internal [Array<String>] namespaces that are not public API
        # @return [ApiReport]
        def api_report(internal)
          errors = {before: @before, after: @after}.flat_map do |role, files|
            files.flat_map { |facts| facts.parse_errors.map { |error| "#{role}/#{facts.file}: #{error}" } }
          end
          language = (@before + @after).map(&:language).uniq
          facts = []
          if errors.empty?
            compare
            @internal = internal
            facts = (api_symbol_facts + api_file_facts).sort_by { |fact| [fact.symbol, fact.kind] }
          end
          ApiReport.new(language: (language.size == 1) ? language.first : "mixed", facts: facts, parse_errors: errors)
        end

        def compare
          @tags = [@before, @after].map do |files|
            files.flat_map(&:tags).group_by(&:id).transform_values { |records| records.map(&:tag) }
          end
          @old = World.new(@before, @consumer)
          @new = World.new(@after, @consumer)
          @before = type_chains(@before, [@old])
          @after = type_chains(@after, [@new])
          @consumer = type_chains(@consumer, [@old, @new])
          @old_symbols = @old.dependency_symbols
          @new_symbols = @new.dependency_symbols
          diff
          build_call_graph
          propagate
          @changed_names = Hash.new { |map, key| map[key] = [] }
          @changes.each_key do |id|
            record = @old_symbols.fetch(id).record
            # Another instance of the class can call a protected method.
            reachable = record.exported || [record, @new_symbols[id]&.record].compact.any? do |version|
              version.body_fingerprint.include?(PROTECTED)
            end
            @changed_names[record.name] << record if METHOD_KINDS.include?(record.kind) && reachable
          end
          find_suspects
          self
        end

        private

        def comparable?
          blocked = false
          {before: @before, after: @after, consumer: @consumer}.each do |role, files|
            if files.empty?
              @uncertainties << "#{role}: no supported files"
              blocked = true
            end
            files.each do |facts|
              facts.parse_errors.each do |error|
                @errors << "#{role}/#{facts.file}: #{error}"
                blocked ||= role != :consumer
              end
            end
          end
          @uncertainties.concat(@errors)
          !blocked
        end

        def diff
          @old_symbols.each do |id, entry|
            before = entry.record
            after = @new_symbols[id]&.record
            kind = if after.nil?
              :removed
            elsif before.exported && !after.exported
              :visibility_restricted
            elsif before.signature != after.signature
              :signature_changed
            elsif before.body_fingerprint != after.body_fingerprint || before.parameters&.defaults != after.parameters&.defaults ||
                @old.scope_kind(id) != @new.scope_kind(id)
              :body_changed
            end
            next unless kind
            # Ruby still defines the class when a dependency stops reopening it.
            # The methods it added there are symbols of their own.
            next if kind == :removed && SCOPE_KINDS.include?(before.kind) && CORE_CONSTANTS.include?(id)

            @changes[id] = SymbolChange.new(
              symbol_id: id, name: before.name, kind: kind, file: (after || before).file,
              before_signature: before.signature, after_signature: after&.signature, via: nil
            )
          end
        end

        # Callee -> callers edges inside the dependency, from both versions so
        # that a caller of a removed method is still reached.
        def build_call_graph
          @edge_calls = Hash.new { |map, key| map[key] = [] }
          @aliases = Set.new
          @unknown_calls = Hash.new { |map, key| map[key] = [] }
          find_reparented
          reached = []
          observed = {}
          [[@before, @old], [@after, @new]].each do |files, world|
            reached << (targets = Hash.new { |map, key| map[key] = [] })
            consumed = Impact.consumed(files)
            files.flat_map(&:calls).each do |call|
              # Class bodies and top-level code run when the file loads.
              owner = call.owner || call.self_scope || MAIN

              entry, _, scope = world.resolve(call)
              # A class body naming its own ancestors is ancestry, tracked apart.
              next if call.owner.nil? && call.dispatch == "constant" && world.lineage(owner).include?(scope)

              query = observed_scope(call, entry, entry, scope)
              observed[owner] ||= query if query

              world.targets(call).each do |entry|
                targets[owner] << entry.id
                next unless entry.origin == :dependency && entry.id != owner

                @callers[entry.id] << owner
                @edge_calls[[entry.id, owner]] << call
              end
              # The core library converts, compares, hashes and iterates
              # the objects it is handed.
              world.protocols(call, consumed).each_value do |entry|
                targets[owner] << entry.id
                @callers[entry.id] << owner unless entry.id == owner
              end
              if call.dispatch == "method" && call.receiver_kind == "unknown"
                @unknown_calls[owner] << call
              end
            end
            world.dependency_symbols.each_value do |entry|
              target = world.alias_target(entry.record)
              next unless target

              @callers[target.id] << entry.id
              @aliases << [target.id, entry.id]
            end
          end
          mark_redirected_callers(*reached, observed)
        end

        # Scopes whose ancestor chain changed (`@reparented`), the ancestors
        # they gained or lost (`@membership`), and scopes with a different set
        # of methods and constants (`@retabled`).
        def find_reparented
          @reparented = {}
          @membership = {}
          @retabled = {}
          before = @old.changed_members(@new)
          after = @new.changed_members(@old)
          (@old.scope_ids & @new.scope_ids).sort.each do |id|
            was = @old.lineage(id)
            now = @new.lineage(id)
            if was == now
              changes = was.flat_map { |owner| Array(before[owner]) + Array(after[owner]) }
              @retabled[id] = changes unless changes.empty?
              next
            end

            @reparented[id] = true
            ((was | now) - (was & now)).each { |ancestor| @membership[ancestor] ||= id }
          end
        end

        # The scope whose ancestry or member table this call observes, when
        # that changed. Reparenting a class changes `rescue P`, `when P`,
        # `P === x` and `x.is_a?(P)` without changing any method.
        def observed_scope(call, entry, current, scope)
          return scope if call.dispatch == "constant" && @membership.key?(scope)
          return unless call.dispatch == "method" && scope && entry.nil? && current.nil?
          return unless %w[const new self].include?(call.receiver_kind)

          if ANCESTRY_QUERIES.include?(call.name)
            scope if @reparented[scope] || @membership.key?(scope)
          elsif TABLE_QUERIES.include?(call.name)
            scope if @reparented[scope] || @retabled[scope]&.any? { |member| observes_member?(call, member) }
          end
        end

        def observes_member?(call, member)
          constant = %w[const_defined? const_get constants].include?(call.name)
          return false if constant == METHOD_KINDS.include?(member.kind)

          call.member_name.nil? || call.member_name == member.name
        end

        # The fallback for a missing member that changed. See {World#fallback}.
        def observed_fallback(call)
          was = @old.fallback(call)&.id
          now = @new.fallback(call)&.id
          hook = was || now
          return unless hook
          # Whether a constant is defined does not depend on its value.
          return hook if was != now || (call.name != "const_defined?" && @changes.key?(hook))

          note_reach(hook)
          nil
        end

        # An unchanged body can still call something else: an added override,
        # mixin or shadowing constant changes what its calls resolve to.
        def mark_redirected_callers(old_targets, new_targets, observed)
          (old_targets.keys | new_targets.keys | observed.keys).sort.each do |owner|
            before = @old_symbols[owner]&.record
            after = @new_symbols[owner]&.record
            next unless before && after

            moved = (old_targets[owner] | new_targets[owner]) - (old_targets[owner] & new_targets[owner])
            moved << observed[owner] if observed[owner]
            next if moved.empty?

            if (direct = @changes[owner])
              if %i[signature_changed visibility_restricted].include?(direct.kind)
                @changes[owner] = direct.with(via: moved.min)
              end
              next
            end

            @changes[owner] = SymbolChange.new(
              symbol_id: owner, name: before.name, kind: :transitive_body_changed, file: after.file,
              before_signature: before.signature, after_signature: after.signature, via: moved.min
            )
          end
        end

        def propagate
          queue = @changes.keys
          queue.each do |callee|
            @callers[callee].each do |caller|
              next if unaffected_caller?(callee, caller)

              if (direct = @changes[caller])
                if %i[signature_changed visibility_restricted].include?(direct.kind) && !direct.via
                  @changes[caller] = direct.with(via: callee)
                  # Its own callers may have been skipped while it looked signature-only.
                  queue << caller
                end
                next
              end

              before = @old_symbols[caller]&.record
              after = @new_symbols[caller]&.record
              next unless before && after

              @changes[caller] = SymbolChange.new(
                symbol_id: caller, name: before.name, kind: :transitive_body_changed, file: after.file,
                before_signature: before.signature, after_signature: after.signature, via: callee
              )
              queue << caller
            end
          end
        end

        # A callee whose only change is a signature every call from this
        # caller still satisfies does nothing new for the caller.
        def unaffected_caller?(callee, caller)
          change = @changes[callee]
          calls = @edge_calls.fetch([callee, caller], [])
          # An alias is the same callable: its own diff already shows a direct change.
          return true if calls.empty? && @aliases.include?([callee, caller]) &&
            change.via.nil? && change.kind != :transitive_body_changed
          return false unless change.kind == :signature_changed && change.via.nil?

          before = @old_symbols[callee]&.record
          after = @new_symbols[callee]&.record
          return false unless before&.parameters && after&.parameters
          return false unless before.body_fingerprint == after.body_fingerprint

          calls.any? && calls.all? do |call|
            call.arguments && before.parameters.accepts?(call.arguments) && after.parameters.accepts?(call.arguments) &&
              same_bindings?(before, after, call.arguments)
          end
        end

        # Unchanged dependency methods that may still reach changed code
        # through something the model cannot follow.
        def find_suspects
          @scope_escapes = {before: Hash.new { |m, k| m[k] = [] }, after: Hash.new { |m, k| m[k] = [] }}
          # `send` and `method` can only run a method: with no method changed, directly or
          # through what it calls, there is nothing for it to reach.
          methods_changed = @changes.each_key.any? { |id| METHOD_KINDS.include?(@old_symbols.fetch(id).record.kind) }
          {before: @before, after: @after}.each do |role, files|
            files.flat_map(&:dynamic_escapes).each do |escape|
              if escape.owner
                next if @changes.empty? || (SEND_KINDS.include?(escape.kind) && !methods_changed)

                @suspects[escape.owner] ||= "dynamic dispatch (#{escape.kind}) at #{escape.file}:#{escape.line}"
              else
                @scope_escapes[role][escape.scope.to_s] << escape
              end
            end
          end
          @unknown_calls.each do |owner, calls|
            call = calls.find { |candidate| may_hit_changed?(candidate) }
            next unless call

            @suspects[owner] ||= "a call to `#{call.name}` on an unresolved receiver at #{call.file}:#{call.line}"
          end
          queue = @suspects.keys
          queue.each do |callee|
            @callers[callee].each do |caller|
              next if @suspects.key?(caller)

              @suspects[caller] = "#{@suspects[callee]} (via #{callee})"
              queue << caller
            end
          end
        end

        # Type the receiver of a chained call, `client.auth_code.x` or
        # `@client.x`, when every world given agrees on the class it is an
        # instance of: the dependency's own calls in their version, the
        # consumer's in both. Each link is a call site of its own, so a link
        # that changed is still reported.
        def type_chains(files, worlds)
          files.map do |facts|
            next facts if facts.calls.none?(&:chain)

            facts.with(calls: facts.calls.map { |call| typed(call, worlds) })
          end
        end

        def typed(call, worlds)
          return call unless call.chain && call.receiver_kind == "unknown"

          types = worlds.map { |world| world.chain_type(call) }.uniq
          type = types.first
          return call unless type && types.size == 1

          call.with(receiver_kind: "new", receiver_path: "::#{type}", target: "#{type}##{call.name}")
        end

        def match_consumer_calls
          unresolved = Hash.new { |map, key| map[key] = [] }
          consumed = Impact.consumed(@consumer)
          @consumer.flat_map(&:calls).each do |call|
            matched = @affected.size
            match_call(call, unresolved)
            match_implicit(call, consumed) if @affected.size == matched
          end
          unresolved.each_value do |calls|
            calls.reject! do |call|
              change = named_change(call)
              @affected << AffectedCall.new(call, change, NAME_MATCH) if change
            end
          end
          unresolved.reject! { |_name, calls| calls.empty? }
          common, particular = unresolved.partition { |name, _calls| common_name?(name) }
          particular.each do |name, calls|
            first = calls.first
            note("unresolved receiver for `#{name}`: #{calls.size} call site(s), first at #{first.file}:#{first.line}", :unresolved_receiver)
          end
          return if common.empty?

          names = common.first(UNREACHED_SHOWN).map { |name, _calls| "`#{name}`" }.join(", ")
          more = (common.size > UNREACHED_SHOWN) ? " and #{common.size - UNREACHED_SHOWN} more" : ""
          first = common.first.last.first
          note("unresolved receivers for #{common.size} common method name(s) (#{names}#{more}): " \
            "#{common.sum { |_name, calls| calls.size }} call site(s), first at #{first.file}:#{first.line}", :unresolved_receiver)
        end

        # A `method_missing` answers names no method has, and a
        # `respond_to_missing?` answers for them. When one changed, came or
        # went, a call on a receiver of unknown type may be one it answers.
        def note_fallbacks
          @fallbacks = []
          FALLBACKS.each do |hook, asked|
            ids = fallback_ids(hook)
            @fallbacks.concat(ids)
            calls = ids.empty? ? [] : @consumer.flat_map(&:calls).select { |call| (asked.nil? || call.name == asked) && unanswered?(call) }
            next if calls.empty?

            more = (ids.size > 1) ? " and #{ids.size - 1} more" : ""
            first = calls.first
            note("`#{ids.first}`#{more} changed and may answer #{asked ? "`#{asked}`" : "calls"} on unresolved receivers: " \
              "#{calls.size} call site(s), first at #{first.file}:#{first.line}", :unresolved_receiver)
          end
        end

        def fallback_ids(hook)
          [@old_symbols, @new_symbols].flat_map(&:values).filter_map do |entry|
            record = entry.record
            next unless entry.origin == :dependency && record.name == hook && METHOD_KINDS.include?(record.kind)

            record.id if @changes.key?(record.id) || !(@old_symbols.key?(record.id) && @new_symbols.key?(record.id))
          end.uniq.sort
        end

        # Whether nothing the model knows answers this call.
        def unanswered?(call)
          return false unless call.dispatch == "method" && !may_hit_changed?(call)

          case call.receiver_kind
          when "unknown" then true
          when "self" then call.in_block && @old.resolve(call).first.nil? && @new.resolve(call).first.nil?
          else false
          end
        end

        def api_symbol_facts
          facts = []
          # A visibility word can name an inherited method, which has no symbol.
          named = @tags.flat_map(&:keys).select { |id| id.match?(/[#.]/) }.map { |id| id.sub(/\.new\z/, "#initialize") }
          (@old_symbols.keys | @new_symbols.keys | named).sort.each do |id|
            before = @old.answering(id)
            after = @new.answering(id)
            next unless before || after
            # A class Ruby defines is not the library's to add or remove.
            next if !(before && after) && SCOPE_KINDS.include?((after || before).kind) && core?(id)

            was = before && api_public?(before, 0)
            now = after && api_public?(after, 1)
            moved = !(@old_symbols.key?(id) && @new_symbols.key?(id))
            fact = lambda do |kind, old = nil, new = nil, detail = nil|
              record = after || before
              sort = record.kind
              sort = METHOD_KINDS[record.singleton ? 1 : 0] if METHOD_KINDS.include?(sort)
              facts << ApiFact.new(kind: kind, symbol: id, symbol_kind: sort, file: record.file, line: record.line,
                before: old, after: new, detail: detail)
            end
            if was && !now
              # What a removed or hidden class held went with it.
              next if api_holder_public?(before, 0) && !api_holder_public?(before, 1)

              fact.call(after ? "visibility_restricted" : "removed", before.signature, after&.signature)
            elsif now && !was
              next if api_holder_public?(after, 1) && !api_holder_public?(after, 0)

              fact.call(before ? "visibility_loosened" : "added", before&.signature, after.signature)
            elsif was && now
              api_changes(id, before, after, fact, moved)
            end
          end
          facts
        end

        # Whether the scope that holds this symbol is public in that version.
        def api_holder_public?(record, side)
          holder = (side.zero? ? @old_symbols : @new_symbols)[record.owner.to_s]&.record
          return true if core?(record.owner.to_s)
          return false unless (side.zero? ? @old : @new).scope_kind(record.owner.to_s)

          !holder.nil? && api_public?(holder, side)
        end

        # moved: one side of the comparison is inherited.
        def api_changes(id, before, after, fact, moved)
          fact.call("deprecated") if api_tag?(id, 1, "deprecated") && !api_tag?(id, 0, "deprecated")
          unless METHOD_KINDS.include?(after.kind)
            sorts = [@old.scope_kind(id) || before.kind, @new.scope_kind(id) || after.kind]
            return fact.call("kind_changed", *sorts) if sorts.first != sorts.last
          end
          if SCOPE_KINDS.include?(after.kind)
            was, now = [@old, @new].map { |world| world.lineage(id) - [id] }
            fact.call("ancestor_removed", was.join(", "), now.join(", "), (was - now).join(", ")) if (was - now).any?
            fact.call("ancestor_added", was.join(", "), now.join(", "), (now - was).join(", ")) if (now - was).any?
            fact.call("load_time_changed") if @old.scope_body(id) != @new.scope_body(id)
            made = %i[before after].map { |role| @scope_escapes[role].fetch(id, []).map(&:snippet).sort }
            fact.call("dynamic_definition_changed") if made.first != made.last
          elsif after.kind == "constant"
            fact.call("value_changed") if before.body_fingerprint != after.body_fingerprint
          elsif before.signature != after.signature
            wider = before.parameters && after.parameters&.covers?(before.parameters)
            kind = {true => "signature_widened", false => "signature_narrowed"}.fetch(wider, "signature_changed")
            fact.call(kind, before.signature, after.signature)
          elsif before.parameters&.defaults != after.parameters&.defaults
            fact.call("default_changed", before.signature, after.signature)
          elsif moved
            fact.call("body_changed") if before.body_fingerprint != after.body_fingerprint
          elsif (change = @changes[id])
            fact.call("body_changed", nil, nil, change.via && "through what it calls")
          end
        end

        def api_file_facts
          was, now = [@before, @after].map { |files| files.map(&:file) }
          facts = (was - now).map { |file| ["file_removed", file] } + (now - was).map { |file| ["file_added", file] }
          facts.map do |kind, name|
            ApiFact.new(kind: kind, symbol: name, symbol_kind: "file", file: name,
              line: nil, before: nil, after: nil, detail: nil)
          end
        end

        # Public: visible in Ruby, and neither it nor a scope around it is
        # hidden by `private_constant`, tagged private, or named internal.
        def api_public?(record, side)
          return false unless record.exported || constructor?(record, side)

          symbols = side.zero? ? @old_symbols : @new_symbols
          names = record.owner.to_s.split("::")
          around = (1..names.size).map { |count| names.first(count).join("::") } - [MAIN]
          [record.id, *around].none? do |path|
            # A comment on a reopened class Ruby defines hides what is added
            # there, not the class.
            (api_tag?(path, side, "private") && !(path == record.id && core?(path))) || @internal.any? { |name| path == name || path.start_with?("#{name}::") } ||
              (path != record.id && symbols[path]&.record&.exported == false)
          end
        end

        # `initialize` is private, but its arguments are those of `new`.
        def constructor?(record, side)
          world = side.zero? ? @old : @new
          record.id.end_with?("#initialize") && world.scope_kind(record.owner) == "class" &&
            !hidden_new?(record.owner, side)
        end

        # Whether the class makes its own `new` private.
        def hidden_new?(id, side)
          declared = (side.zero? ? @old_symbols : @new_symbols)["#{id}.new"]
          declared ? !declared.record.exported : api_tag?("#{id}.new", side, "private")
        end

        def api_tag?(id, side, tag)
          @tags[side].fetch(id, []).include?(tag)
        end

        # Operators and conversions nearly every class defines. A call to one
        # on a receiver of unknown type says little, so they share one line.
        def common_name?(name)
          !name.match?(/\A[a-z_]/i) || name.match?(/\Ato_[a-z]+\z/) || COMMON_NAMES.include?(name)
        end

        # A class that can no longer be constructed: it became a module, or
        # made `new` private.
        def lost_constructor(call)
          return unless call.dispatch == "method" && call.name == "new" && call.receiver_kind == "const"

          scope = @old.named_scope(call)
          return unless scope && @old.scope_kind(scope) == "class" && @old.dependency_scope?(scope)
          return if @new.symbol("#{scope}.new")

          kind = if @new.scope_kind(scope) == "module"
            :removed
          elsif hidden_new?(scope, 1) && !hidden_new?(scope, 0) && !call.bypass_visibility
            :visibility_restricted
          end
          record = kind && @old.answering("#{scope}#initialize")
          return unless record

          SymbolChange.new(symbol_id: "#{scope}.new", name: "new", kind: kind, file: record.file,
            before_signature: record.signature, after_signature: nil)
        end

        def match_call(call, unresolved)
          if (lost = lost_constructor(call))
            @affected << AffectedCall.new(call, lost, "constructor")
            return
          end
          entry, matched_by, scope = @old.resolve(call)
          current, = @new.resolve(call)
          # Losing a lookup path is observable even when the declaration survives.
          if entry&.origin == :dependency && !current && @new_symbols.key?(entry.id)
            record = entry.record
            change = SymbolChange.new(symbol_id: entry.id, name: record.name, kind: :removed,
              file: record.file, before_signature: record.signature, after_signature: nil)
            @affected << AffectedCall.new(call, change, "dispatch")
            return
          end
          observed = observed_scope(call, entry, current, scope)
          observed ||= observed_fallback(call) unless entry || current
          if observed
            record = (@old_symbols[observed] || @new_symbols[observed])&.record
            change = SymbolChange.new(
              symbol_id: observed, name: record&.name || observed.split("::").last, kind: :body_changed, file: record&.file || call.file,
              before_signature: record&.signature, after_signature: record&.signature,
              via: @membership[observed]
            )
            @affected << AffectedCall.new(call, change, "ancestry")
            return
          end
          if current&.origin == :dependency && current.id != entry&.id
            # A method such as `to_s` came from outside the model before.
            added = call.dispatch == "method" && (call.name != "new" || @old.dependency_scope?(scope))
            return match_redirect(call, entry, current) if entry || added
          end
          if entry
            match_resolved(call, entry, matched_by) if entry.origin == :dependency
          elsif call.dispatch == "method"
            match_unresolved(call, scope, unresolved)
          end
        end

        # Class bodies and top-level code run once, when the file loads, and
        # can change state any consumer reads. Their reach is not modelled.
        def note_load_time
          bodies = [load_time_bodies(@before), load_time_bodies(@after)]
          reached = @reached = reached_scopes
          loaded = @loaded = loaded_files(reached)
          concerned = reached_files(reached, loaded)
          blocker = load_blockers(loaded).min
          required = []
          unreached = []
          @changes.values.sort_by(&:symbol_id).each do |change|
            id = change.symbol_id
            next unless @old.scope_body(id) || @new.scope_body(id)

            differs = @old.scope_body(id) != @new.scope_body(id)
            next unless change.via || change.kind == :transitive_body_changed || differs

            files = load_time_files(id, *bodies)
            file = (id == MAIN) ? files.find { |candidate| concerned.include?(candidate) } : files.first
            if (id == MAIN) ? file : reached.include?(id)
              what = differs ? "changed" : "runs changed code"
              load_change("load-time code of #{id} #{what} (#{file || change.file})", :load_time_reached)
            elsif (run = files.find { |candidate| loaded.include?(candidate) })
              required << ((id == MAIN) ? "#{id} (#{run})" : id)
            else
              unreached << ((id == MAIN && files.any?) ? "#{id} (#{files.first})" : id)
            end
          end
          message = scopes_message(required, "of files the consumer requires")
          load_change(message, :load_time_required) if message
          if loaded.any? && blocker.nil?
            message = scopes_message(unreached, "of files the consumer does not load")
            @ruled << [message, :load_time_unreached] if message
          elsif (message = scopes_message(unreached, "the consumer does not reach"))
            note(message + computed_path(loaded, blocker), :load_time_unreached)
          end
          note_outside_requires(loaded, blocker)
        end

        # A dependency the consumer neither requires nor names can only reach
        # it through another library, and what other libraries do with it is
        # not checked. What is left to doubt is then ruled out, and says so.
        def rule_out_untouched
          return unless untouched?

          @uncertainties.select { |message| UNTOUCHED.include?(@checks[message]) }.each do |message|
            @uncertainties.delete(message)
            @ruled << ["#{message}; the consumer neither requires nor names this dependency", @checks.delete(message)]
          end
        end

        def untouched?
          # What a file loads, and the globals it uses, are only read for Ruby.
          return false if (@before + @after + @consumer).any? { |facts| facts.language != "ruby" }
          return false unless @loaded.empty? && @affected.empty? && @load_changes.empty?
          return false if @consumer.flat_map(&:dynamic_loads).any? { |load| !load.start_with?("const_get ", "Zeitwerk ") }
          # A global the dependency assigns reaches whoever reads it.
          return false if (@before + @after).flat_map(&:global_writes).intersect?(@consumer.flat_map(&:global_reads))
          # A class Ruby defines is everyone's: reaching it is not reaching
          # the dependency, unless the dependency changed something there.
          own = ->(id) { id != MAIN && !core?(id) }
          return false if @reached.any? { |id| own.call(id) && (@old.dependency_scope?(id) || @new.dependency_scope?(id)) }
          return false if @reached_symbols.any? { |id| own.call(id) && (@old_symbols[id] || @new_symbols[id])&.origin == :dependency }

          met = (@changes.keys + (@fallbacks || [])).uniq.select { |id| shared?(id) }
          return true if met.empty?
          # A name computed when the program runs may be any of them.
          return false if @consumer.any? { |facts| facts.dynamic_escapes.any? }

          written = constant_names(@consumer).merge(@consumer.flat_map(&:calls).map(&:name))
          met.none? do |id|
            name = (@old_symbols[id] || @new_symbols[id])&.record&.name.to_s
            name.empty? || implicit?(name) || written.include?(name)
          end
        end

        # Whether Ruby calls a method of this name itself, with no call
        # written: an operator, or a name in a protocol of the language.
        def implicit?(name)
          !name.match?(/\A[a-z_]/i) || IMPLICIT_NAMES.include?(name)
        end

        def core?(id)
          root = id.split(/::|#|\./).first.to_s
          CORE_CONSTANTS.include?(root) || CORE_ROOTS.include?(root)
        end

        # Whether a changed symbol lives where code can meet it without
        # naming the dependency: at top level, or in a class Ruby defines or
        # the consumer declares.
        def shared?(id)
          return false if id == MAIN

          record = (@old_symbols[id] || @new_symbols[id])&.record
          owner = (record && !SCOPE_KINDS.include?(record.kind)) ? record.owner.to_s : id
          owner.empty? || owner == MAIN || core?(owner) ||
            @consumer.any? { |facts| (facts.scopes || []).any? { |scope| scope.id == owner } }
        end

        # Code that runs when the consumer loads the dependency, and changed:
        # a change in behaviour, like a changed method the consumer calls.
        def load_change(message, check)
          @load_changes << [message, check] unless @load_changes.any? { |known, _| known == message }
        end

        # What keeps a file from being ruled out as never loaded: something
        # the consumer runs loads files by a name the model cannot read.
        #
        # @param loaded [Set<String>] files the consumer loads
        # @return [Array<String>]
        def load_blockers(loaded)
          lists = [@before, @after].map { |files| files.select { |facts| loaded.include?(facts.file) } }
          found = @consumer.flat_map(&:dynamic_loads).reject { |load| load.start_with?("const_get ", "Zeitwerk ") }
          lists.each do |files|
            lazy = files.any? { |facts| facts.autoloads.any? }
            found.concat(files.flat_map(&:dynamic_loads).reject { |load| !lazy && load.start_with?("const_get ") })
          end
          found
        end

        def computed_path(loaded, blocker)
          (loaded.any? && blocker) ? " (may be loaded by a computed path: #{blocker})" : ""
        end

        # A file that starts or stops requiring a library outside the
        # dependency changes what is loaded, whatever else it does.
        def note_outside_requires(loaded, blocker)
          was, now = [@before, @after].map { |files| outside_requires(files) }
          (was.keys & now.keys).sort.each do |file|
            added = (now[file] - was[file]).sort
            dropped = (was[file] - now[file]).sort
            next if added.empty? && dropped.empty?

            parts = []
            parts << "now requires #{added.map { |path| "`#{path}`" }.join(", ")}" unless added.empty?
            parts << "no longer requires #{dropped.map { |path| "`#{path}`" }.join(", ")}" unless dropped.empty?
            message = "#{file} #{parts.join(" and ")}"
            if loaded.include?(file)
              load_change(message, :requires_changed)
            elsif loaded.any? && blocker.nil?
              @ruled << ["#{message}; the consumer does not load it", :requires_changed]
            else
              note(message + computed_path(loaded, blocker), :requires_changed)
            end
          end
        end

        # @return [Hash{String => Set<String>}] file => required paths that name no dependency file
        def outside_requires(files)
          known = files.to_set(&:file)
          files.to_h do |facts|
            paths = facts.requires.reject(&:relative).map(&:path).reject { |path| known.include?(feature(path)) }
            [facts.file, paths.to_set]
          end
        end

        # @return [String, nil]
        def scopes_message(scopes, where)
          return if scopes.empty?

          shown = scopes.first(UNREACHED_SHOWN).join(", ")
          more = (scopes.size > UNREACHED_SHOWN) ? " and #{scopes.size - UNREACHED_SHOWN} more" : ""
          "load-time code changed in #{scopes.size} scope(s) #{where}: #{shown}#{more}"
        end

        # Dependency files the consumer loads: those it requires by a literal
        # path, those they require in turn, and those an `autoload` in one of
        # them names for a constant that is used. Requiring a file runs its
        # load-time code whether or not the consumer names anything in it.
        #
        # A constant counts as used when the consumer reaches it, or when the
        # consumer or a loaded file writes its name anywhere. That errs
        # towards loading.
        #
        # @param reached [Set<String>] scope ids the consumer reaches
        # @return [Set<String>] file names
        def loaded_files(reached)
          loaded = Set.new
          [@before, @after].each do |files|
            known = files.to_h { |facts| [facts.file, facts] }
            seen = Set.new
            named = constant_names(@consumer)
            lazy = []
            queue = @consumer.flat_map(&:requires).reject(&:relative).map { |record| feature(record.path) }
            until queue.empty?
              facts = known[queue.shift]
              if facts && seen.add?(facts.file)
                facts.requires.each do |record|
                  path = record.relative ? File.expand_path(record.path, "/#{File.dirname(facts.file)}")[1..] : record.path
                  queue << feature(path)
                end
                named.merge(constant_names([facts]))
                lazy.concat(facts.autoloads)
              end
              next unless queue.empty?

              used, lazy = lazy.partition { |record| reached.include?(record.const) || named.include?(record.const.split("::").last) }
              queue.concat(used.map { |record| feature(record.path) })
            end
            loaded.merge(seen)
          end
          loaded
        end

        # @return [Set<String>] every name written as part of a constant
        def constant_names(files)
          files.each_with_object(Set.new) do |facts, names|
            facts.calls.each do |call|
              [call.target, call.receiver_path].each { |path| names.merge(path.to_s.split("::")) }
            end
            (facts.scopes || []).each do |scope|
              [scope.superclass, *scope.includes, *scope.extends, *scope.prepends].each { |path| names.merge(path.to_s.split("::")) }
            end
            facts.mixins.each { |mixin| names.merge(mixin.path.to_s.split("::")) }
          end
        end

        def feature(path)
          path.end_with?(".rb") ? path : "#{path}.rb"
        end

        # @return [Hash{String => Hash{String => String}}] scope id => file => fingerprint
        def load_time_bodies(files)
          files.each_with_object(Hash.new { |map, key| map[key] = {} }) do |facts, found|
            (facts.scopes || []).each do |scope|
              found[scope.id][scope.file] = scope.body_fingerprint if scope.body_fingerprint
            end
          end
        end

        # The files whose load-time code of `id` differs, or every file
        # holding some when only what it calls changed.
        def load_time_files(id, before, after)
          was = before.fetch(id, {})
          now = after.fetch(id, {})
          changed = (was.keys | now.keys).reject { |file| was[file] == now[file] }
          (changed.empty? ? (was.keys | now.keys) : changed).sort
        end

        # Load-time code is taken to set up its own scope. It concerns the
        # consumer when the consumer can reach that scope: by naming it, by
        # inheriting from it, or through the code its calls run.
        #
        # @return [Set<String>] scope ids
        def reached_scopes
          callees = Hash.new { |map, key| map[key] = Set.new }
          @callers.each { |callee, callers| callers.each { |caller| callees[caller] << callee } }
          consumed = Impact.consumed(@consumer)
          scopes = Set.new
          queue = []
          [@old, @new].each do |world|
            @consumer.flat_map(&:calls).each do |call|
              named = world.named_scope(call)
              scopes << named if named
              _, _, scope = world.resolve(call)
              scopes << scope if scope
              queue.concat(world.targets(call).map(&:id))
              queue.concat(world.protocols(call, consumed).each_value.map(&:id))
            end
            @consumer.flat_map { |facts| facts.scopes || [] }.each { |scope| scopes.merge(world.ancestors(scope.id)) }
          end
          @reached_symbols = Set.new
          until queue.empty?
            id = queue.shift
            next unless @reached_symbols.add?(id)

            queue.concat(callees[id].to_a)
          end
          @reached_symbols.each do |id|
            record = (@old_symbols[id] || @new_symbols[id])&.record
            next unless record

            scopes << (SCOPE_KINDS.include?(record.kind) ? id : record.owner)
          end
          closed = Set.new
          scopes.each do |id|
            [@old, @new].each { |world| closed.merge(world.ancestors(id)) }
            parts = id.to_s.split("::")
            parts.each_index { |index| closed << parts[0..index].join("::") }
          end
          closed.delete("")
          closed
        end

        # Files declaring anything the consumer reaches.
        # Top-level code concerns the consumer when its file declares
        # something reached. A file the consumer is not seen to load only
        # counts for what no loaded file declares: reopening a namespace the
        # consumer got elsewhere does not show the file ran.
        #
        # @param scopes [Set<String>] reached scope ids
        # @param loaded [Set<String>] files the consumer requires
        # @return [Set<String>] file names
        def reached_files(scopes, loaded)
          lists = [@before, @after]
          elsewhere = lists.flatten.select { |facts| loaded.include?(facts.file) }
            .flat_map { |facts| (facts.scopes || []).map(&:id) }.to_set
          files = Set.new
          lists.each do |facts_list|
            facts_list.each do |facts|
              open = loaded.include?(facts.file)
              files << facts.file if (facts.scopes || []).any? do |scope|
                scope.id != MAIN && scopes.include?(scope.id) && (open || !elsewhere.include?(scope.id))
              end || facts.symbols.any? { |record| @reached_symbols.include?(record.id) }
            end
          end
          files
        end

        # What naming a class observes besides the call itself: the code its
        # body runs at load time, and the methods Ruby calls on its own.
        def match_implicit(call, consumed)
          scope = @old.named_scope(call) || @new.named_scope(call)
          return unless scope

          loaded = @changes[scope]
          if loaded && loaded.kind != :removed && SCOPE_KINDS.include?(@old_symbols[scope]&.record&.kind)
            @affected << AffectedCall.new(call, loaded, "receiver")
            return
          end
          was = @old.protocols(call, consumed)
          now = @new.protocols(call, consumed)
          change = (was.keys | now.keys).sort_by(&:first).filter_map { |key| protocol_change(was[key], now[key]) }.first
          @affected << AffectedCall.new(call, change, "protocol") if change
        end

        # The change to one implicitly called method: its own, or a different
        # method answering after the upgrade.
        def protocol_change(prior, current)
          same = prior&.id == current&.id
          own = @changes[prior.id] if same && prior
          return if same && !own

          record = (current || prior).record
          SymbolChange.new(
            symbol_id: record.id, name: record.name, file: record.file,
            kind: (own&.kind == :transitive_body_changed) ? own.kind : :body_changed,
            before_signature: prior&.record&.signature, after_signature: current&.record&.signature,
            via: own&.via, replaces: (prior && current && !own) ? prior.id : nil
          )
        end

        # The call resolves to a different dependency symbol after the upgrade:
        # an added override or mixin replaces an unchanged inherited method.
        def match_redirect(call, entry, current)
          target = @new_symbols.fetch(current.id).record
          prior = entry && @old_symbols.fetch(entry.id, entry).record
          change = SymbolChange.new(
            symbol_id: target.id, name: target.name, kind: :body_changed, file: target.file,
            before_signature: prior ? prior.signature : "(?)", after_signature: target.signature,
            replaces: entry&.id
          )
          result = if prior.nil?
            added_method(call, target, change)
          elsif prior.exported && !target.exported && call.dispatch == "method" &&
              !call.bypass_visibility && call.receiver_kind != "self" && target.name != "initialize"
            change.with(kind: :visibility_restricted)
          else
            compare_arity(call, prior, target, change)
          end
          # The new target may be unchanged text that now reaches changed code.
          own = @changes[current.id]
          result ||= classify(call, current, own) if own && @old_symbols.key?(current.id)
          @affected << AffectedCall.new(call, result, "dispatch") if result
          note_reach(current.id) unless result
        end

        # The previous method was inherited from outside the model, so its
        # arity is unknown. The consumer's call worked before; it breaks when
        # the added one rejects it.
        def added_method(call, target, change)
          unless call.arguments && target.parameters
            return change unless call.name == "new"

            note("unresolved arguments for #{target.id} at #{call.file}:#{call.line}", :unresolved_arguments)
            return
          end
          target.parameters.accepts?(call.arguments) ? change : change.with(kind: :signature_changed)
        end

        def match_resolved(call, entry, matched_by)
          change = @changes[entry.id]
          change &&= classify(call, entry, change)
          @affected << AffectedCall.new(call, change, matched_by) if change
          note_reach(entry.id) unless @changes.key?(entry.id)
        end

        def match_unresolved(call, scope, unresolved)
          case call.receiver_kind
          when "const", "new", "literal"
            return unless @old.dependency_scope?(scope) || @new.dependency_scope?(scope)

            change = @changes[scope]
            if change
              @affected << AffectedCall.new(call, change, "receiver")
            else
              note_generated(call, scope)
            end
          when "self"
            note_generated(call, call.self_scope) if call.self_scope
            unresolved[call.name] << call if call.in_block && may_hit_changed?(call)
          when "unknown"
            unresolved[call.name] << call if may_hit_changed?(call)
          end
        end

        # A bare call inside a block may run with another `self`, as the body
        # of an RSpec example does. When one dependency method has the name
        # and the consumer defines none, the call is taken to be that method.
        # It is a likely match, not a proven one, so it never reads as a break.
        def named_change(call)
          return unless call.receiver_kind == "self" && !CORE_CALLS.include?(call.name)
          return if consumer_names.include?(call.name)

          ids = dependency_names[call.name]
          @changes[ids.first] if ids&.size == 1
        end

        def consumer_names
          @consumer_names ||= @consumer.flat_map(&:symbols).select { |record| METHOD_KINDS.include?(record.kind) }
            .to_set(&:name)
        end

        def dependency_names
          @dependency_names ||= [@old_symbols, @new_symbols].flat_map(&:values).each_with_object({}) do |entry, names|
            (names[entry.record.name] ||= Set.new) << entry.id if METHOD_KINDS.include?(entry.record.kind)
          end.transform_values(&:to_a)
        end

        # Whether a call on a receiver of unknown type could be a call to a
        # changed dependency method: the name matches and the old arity accepts it.
        def may_hit_changed?(call)
          @changed_names.fetch(call.name, []).any? do |record|
            record.parameters.nil? || call.arguments.nil? || record.parameters.accepts?(call.arguments)
          end
        end

        # A method that is not declared statically on a scope whose ancestry
        # generates methods at load time.
        def note_generated(call, scope)
          return if call.name == "new" && call.receiver_kind == "const"

          generator = (@old.ancestors(scope) | @new.ancestors(scope)).find do |ancestor|
            before = @scope_escapes[:before].fetch(ancestor, [])
            after = @scope_escapes[:after].fetch(ancestor, [])
            (before + after).any? && (@changes.any? || before.map(&:snippet).sort != after.map(&:snippet).sort)
          end
          return unless generator

          escape = (@scope_escapes[:before].fetch(generator, []) + @scope_escapes[:after].fetch(generator, [])).first
          # One note for each generator and name, however many calls there are.
          key = "\0#{generator} defines methods dynamically (#{escape.kind} at #{escape.file}:#{escape.line}); `#{call.name}`"
          note(key, :dynamic_definition)
          sites = (@generated[key] ||= [])
          site = "#{call.file}:#{call.line}"
          sites << site unless sites.include?(site)
        end

        # Narrow a symbol change to what this call site can observe. Returns
        # nil when the call is unaffected.
        def classify(call, entry, change)
          prior = @old_symbols.fetch(entry.id).record
          case change.kind
          when :removed
            # A call that falls back to another dependency symbol is a redirect.
            change
          when :signature_changed, :body_changed
            compare_arity(call, prior, @new_symbols.fetch(entry.id).record, change)
          when :visibility_restricted
            return change unless call.bypass_visibility || call.dispatch == "super" || call.receiver_kind == "self"

            compare_arity(call, prior, @new_symbols.fetch(entry.id).record, change)
          else
            change
          end
        end

        def same_bindings?(prior, current, shape)
          a = prior.parameters
          b = current.parameters
          return true unless a && b

          a.evaluated_defaults(shape) == b.evaluated_defaults(shape) && a.captures(shape) == b.captures(shape)
        end

        def compare_arity(call, prior, current, change)
          # `via` on a direct change means something it calls changed too.
          same_body = prior.body_fingerprint == current.body_fingerprint && change.via.nil? && same_bindings?(prior, current, call.arguments)
          if prior.signature == current.signature
            return same_body ? nil : change.with(kind: :body_changed)
          end

          arguments = call.arguments
          unless arguments && prior.parameters && current.parameters && prior.parameters.accepts?(arguments)
            note("unresolved arguments for #{prior.id} at #{call.file}:#{call.line}", :unresolved_arguments)
            return
          end
          return change.with(kind: :signature_changed) unless current.parameters.accepts?(arguments)

          same_body ? nil : change.with(kind: :body_changed)
        end

        # Dynamic dispatch in the consumer only matters when it can land in
        # the dependency and the dependency changed.
        def check_consumer_escapes
          return if @changes.empty?

          unresolved = []
          @consumer.flat_map(&:dynamic_escapes).each do |escape|
            call = escape.call
            next unless call

            case call.receiver_kind
            when "const", "new"
              scope = @old.resolve_const(call.receiver_path, call.nesting)
              next unless dependency_ancestry?(scope)
            when "self"
              next unless call.self_scope && dependency_ancestry?(call.self_scope)
            when "literal"
              next
            else
              unresolved << escape
              next
            end
            note("dynamic dispatch (#{escape.kind}) at #{escape.file}:#{escape.line}", :dynamic_dispatch)
          end
          return if unresolved.empty?

          first = unresolved.first
          note(
            "dynamic dispatch on unresolved receivers: #{unresolved.size} call site(s), " \
            "first at #{first.file}:#{first.line}", :dynamic_dispatch
          )
        end

        def dependency_ancestry?(scope)
          (@old.ancestors(scope) | @new.ancestors(scope)).any? do |ancestor|
            @old.dependency_scope?(ancestor) || @new.dependency_scope?(ancestor)
          end
        end

        def note(message, check)
          return if @uncertainties.include?(message)

          @uncertainties << message
          @checks[message] = check
        end

        # Note that `id`, which the consumer calls, may reach changed code
        # through something the model cannot follow. One note for each such
        # thing, however many of the consumer's calls lead to it.
        def note_reach(id)
          suspect = @suspects[id] or return
          key = "\0#{suspect.split(" (via ", 2).first}"
          note(key, :hidden_reach)
          entries = (@reach[key] ||= [])
          entries << id unless entries.include?(id)
        end

        def fold_generated
          @generated.each do |key, sites|
            where = if sites.size == 1
              "at #{sites.first} is not statically resolvable"
            else
              "is not statically resolvable at #{sites.size} call sites, first at #{sites.first}"
            end
            message = "#{key.delete_prefix("\0")} #{where}"
            @uncertainties[@uncertainties.index(key)] = message
            @checks[message] = @checks.delete(key)
          end
        end

        def fold_reach
          @reach.each do |key, entries|
            more = entries.size - REACH_SHOWN
            through = entries.first(REACH_SHOWN).join(", ")
            through += " and #{more} more" if more.positive?
            message = "#{key.delete_prefix("\0")} may reach changed code: called through #{through}"
            @uncertainties[@uncertainties.index(key)] = message
            @checks[message] = @checks.delete(key)
          end
        end

        def build_report
          breaking = @affected.any? { |hit| hit.change.breaking? && hit.matched_by != NAME_MATCH }
          strict = if breaking
            :breaking
          elsif @uncertainties.any?
            :unknown
          elsif @affected.any? || @load_changes.any?
            :behavioral
          else
            :safe
          end
          verdict = if breaking
            :breaking
          elsif !@comparable
            :unknown
          elsif @affected.any? || @load_changes.any?
            :behavioral
          else
            :safe
          end
          found = findings
          counts = LEVELS.first(3).map { |level| found.count { |finding| finding.level == level } }
          loads = @load_changes.empty? ? "" : "#{@load_changes.size} load-time change(s), "
          summary = "#{verdict.to_s.upcase}: #{@affected.size} affected call site(s), #{loads}" \
            "#{@uncertainties.size} uncertainty reason(s)."
          summary = "#{summary} #{counts[2]} unchecked." if strict != verdict
          escapes = (@before + @after + @consumer).flat_map(&:dynamic_escapes)
          Report.new(verdict, summary, @changes.values, @affected, escapes, @errors, @uncertainties, strict, found)
        end

        # The report as one list, most urgent first; within a level, the
        # finding with the most call sites first.
        def findings
          groups = @affected.group_by { |hit| [hit.change.symbol_id, hit.change.kind, hit.matched_by == NAME_MATCH] }
          found = groups.map do |(id, kind, likely), hits|
            sites = hits.map { |hit| {file: hit.call.file, line: hit.call.line} }.uniq.sort_by(&:values)
            Finding.new(
              level: (hits.first.change.breaking? && !likely) ? :breaks : :changed, check: kind, subject: id,
              message: likely ? "#{id}: #{kind} (likely: matched by name only)" : "#{id}: #{kind}", sites: sites
            )
          end
          found.concat(@uncertainties.map do |message|
            Finding.new(level: :unchecked, check: @checks.fetch(message, :not_comparable), subject: nil, message: message, sites: [])
          end)
          found.concat(@load_changes.map do |message, check|
            Finding.new(level: :changed, check: check, subject: nil, message: message, sites: [])
          end)
          if @comparable
            found.concat(@ruled.map do |message, check|
              Finding.new(level: :ruled_out, check: check, subject: nil, message: message, sites: [])
            end)
            failed = @checks.values.to_set.merge((@load_changes + @ruled).map(&:last))
            found.concat(CHECKS.except(*failed).map do |check, message|
              Finding.new(level: :ruled_out, check: check, subject: nil, message: message, sites: [])
            end)
          end
          found.each_with_index.sort_by do |finding, index|
            [LEVELS.index(finding.level), -finding.sites.size, finding.subject.to_s, index]
          end.map(&:first)
        end
      end

      module_function

      # Constructions whose result is only the receiver of another call, as
      # in `A.new.name`: both calls start at the same offset.
      #
      # @param files [Array<FileFacts>]
      # @return [Set<Array>] `[file, offset, receiver_path]`
      def consumed(files)
        files.flat_map(&:calls).each_with_object(Set.new) do |call, found|
          next unless call.dispatch == "method" && call.receiver_kind == "new" && call.name != "new"

          found << [call.file, call.offset, call.receiver_path]
        end
      end

      # Diff extracted FileFacts between two dependency versions, including
      # fixed-point propagation through the dependency's own call graph.
      #
      # @param before [Array<FileFacts>]
      # @param after [Array<FileFacts>]
      # @return [Array<SymbolChange>]
      def diff_symbol_facts(before, after)
        Analysis.new(before, after, []).compare.changes.values
      end

      # What changed in the public API between two versions of a library,
      # as neutral facts. Which fact calls for which version bump is the
      # caller's policy.
      #
      # @param before [Array<FileFacts>]
      # @param after [Array<FileFacts>]
      # @param internal [Array<String>] namespaces that are not public API
      # @return [ApiReport]
      def api(before:, after:, internal: [])
        Analysis.new(before, after, []).api_report(internal)
      end

      # Analyze the impact of upgrading a dependency (before -> after) on a consumer.
      #
      # @param before [Array<FileFacts>]
      # @param after [Array<FileFacts>]
      # @param consumer [Array<FileFacts>]
      # @return [Report]
      def analyze(before:, after:, consumer:)
        Analysis.new(before, after, consumer).report
      end
    end
  end
end
