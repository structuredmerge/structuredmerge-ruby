# frozen_string_literal: true

require "prism"

# Every nomono call in the local modular gemfile templates opts into relative
# paths, so Gemfile.lock PATH remotes are identical across checkout locations.
RSpec.describe "nomono local gemfile templates" do
  def template_path(name)
    File.expand_path("../../lib/kettle/jem/templates/gemfiles/modular/#{name}.gemfile.example", __dir__)
  end

  def nodes(node, &block)
    return enum_for(:nodes, node) unless block

    yield node
    node.compact_child_nodes.each { |child| nodes(child, &block) }
  end

  def hash_keys(node)
    nodes(node).grep(Prism::AssocNode).filter_map { |assoc| assoc.key.unescaped.to_sym if assoc.key.is_a?(Prism::SymbolNode) }
  end

  # Keys from inline keywords plus any `**options` splat, following the
  # splatted local through `shared.merge(...)` to its own literal.
  def nomono_option_keys(call, writes)
    args = call.arguments&.arguments.to_a
    keys = hash_keys(Prism::ArgumentsNode.new(nil, nil, 0, 0, args))
    pending = nodes(call).grep(Prism::AssocSplatNode).map { |splat| splat.value.name }
    until pending.empty?
      value = writes.fetch(pending.shift)
      keys.concat(hash_keys(value))
      pending.concat(nodes(value).grep(Prism::LocalVariableReadNode).map(&:name))
    end
    keys
  end

  %w[coverage_local documentation_local style_local templating_local].each do |name|
    it "opts every nomono call in #{name}.gemfile into relative paths" do
      tree = Prism.parse(File.read(template_path(name))).value
      writes = nodes(tree).grep(Prism::LocalVariableWriteNode).to_h { |write| [write.name, write.value] }
      calls = nodes(tree).grep(Prism::CallNode).select { |call| call.name == :eval_nomono_gems }

      expect(calls).not_to be_empty
      calls.each do |call|
        expect(nomono_option_keys(call, writes)).to include(:relative_paths), "#{name} line #{call.location.start_line}"
      end
    end
  end
end
