# frozen_string_literal: true

require "fileutils"
require "tmpdir"
require "yaml"

RSpec.describe Kettle::Jem do
  describe "templates remembered between runs" do
    around do |example|
      Dir.mktmpdir("kettle-jem-remembered") do |root|
        @root = root
        example.run
      end
    end

    before do
      write("example.gemspec", <<~RUBY)
        Gem::Specification.new do |spec|
          spec.name = "example"
          spec.summary = "Example gem"
        end
      RUBY
    end

    let(:lock) { YAML.safe_load_file(File.join(@root, ".structuredmerge/kettle-jem.lock")) }

    def write(path, content)
      target = File.join(@root, path)
      FileUtils.mkdir_p(File.dirname(target))
      File.write(target, content)
    end

    def read(path) = File.read(File.join(@root, path))

    def configure(target, option = "preference: template")
      write(".structuredmerge/kettle-jem.yml", <<~YAML)
        templates:
          root: template
          apply: true
          entries:
            - #{target}
        files:
          #{target}:
            strategy: merge
            #{option}
      YAML
    end

    # Applies a template, and again: the second run must have nothing to do.
    def apply(target, template)
      write("template/#{target}.example", template)
      described_class.apply_project(@root, env: {})
      once = read(target)
      repeated = described_class.apply_project(@root, env: {})
      expect(read(target)).to eq(once)
      expect(repeated.fetch(:changed_files)).not_to include(target)
      once
    end

    def yaml(engines, extra = "")
      "engines:\n#{engines.map { |engine| "  - #{engine}\n" }.join}level: 1\n#{extra}"
    end

    {
      "settings.yml" => ->(items, level) { "engines:\n#{items.map { |item| "  - #{item}\n" }.join}level: #{level}\n" },
      "settings.toml" => ->(items, level) { "engines = [\n#{items.map { |item| "  \"#{item}\",\n" }.join}]\nlevel = #{level}\n" },
      "settings.json" => ->(items, level) { "{\n  \"engines\": [\n#{items.map { |item| "    \"#{item}\"" }.join(",\n")}\n  ],\n  \"level\": #{level}\n}\n" }
    }.each do |target, file|
      it "brings only what is new in a template into #{target}" do
        configure(target)
        write(target, file.call(%w[ruby], 1))

        # No template is remembered: the project's list stands.
        expect(apply(target, file.call(%w[ruby jruby], 1))).to eq(file.call(%w[ruby], 1))
        expect(lock.fetch("applied_templates")).to eq(target => file.call(%w[ruby jruby], 1).split("\n", -1))
        # A new item is added; the one the project does without stays out.
        expect(apply(target, file.call(%w[ruby jruby truffleruby], 1))).to eq(file.call(%w[ruby truffleruby], 1))
        # A value the project changed stands, and a retired item goes.
        write(target, file.call(%w[ruby truffleruby mine], 5))
        expect(apply(target, file.call(%w[ruby jruby], 2))).to eq(file.call(%w[ruby mine], 5))
        # A value the project never touched follows the template.
        write(target, file.call(%w[ruby mine], 2))
        expect(apply(target, file.call(%w[ruby jruby], 3))).to eq(file.call(%w[ruby mine], 3))
      end
    end

    {
      "bin/tool.bash" => ["A=1\nB=1\n", "A=2\n", "A=2\nB=1\n", "A=1\nB=1\n# New.\nC=3\n", "A=2\n# New.\nC=3\n"],
      "sig/example.rbs" => [
        "class A\n  def a: () -> void\n  def b: () -> void\nend\n",
        "class A\n  def a: () -> String\nend\n",
        "class A\n  def a: () -> String\n  def b: () -> void\nend\n",
        "class A\n  def a: () -> void\n  def b: () -> void\n  def c: () -> void\nend\n",
        "class A\n  def a: () -> String\n  def c: () -> void\nend\n"
      ]
    }.each do |target, (template, mine, first, newer, merged)|
      it "remembers the template of #{target}" do
        configure(target, target.end_with?(".bash") ? "file_type: bash" : "preference: destination")
        write(target, mine)

        expect(apply(target, template)).to eq(first)
        write(target, mine)
        expect(apply(target, template)).to eq(mine)
        expect(apply(target, newer)).to eq(merged)
      end
    end

    it "keeps a key and a comment the project removed out of the file" do
      configure("settings.yml")
      apply("settings.yml", "# About.\na: 1\n# More.\nb: 1\nc: 1\n")
      write("settings.yml", "a: 1\nc: 1\n")

      expect(apply("settings.yml", "# About.\na: 1\n# More.\nb: 2\nc: 1\nd: 1\n")).to eq("a: 1\nc: 1\nd: 1\n")
    end

    it "keeps remembering a template a run does not apply" do
      configure("settings.yml")
      apply("settings.yml", yaml(%w[ruby jruby]))
      write(".structuredmerge/kettle-jem.yml", read(".structuredmerge/kettle-jem.yml").sub("strategy: merge", "strategy: keep_destination"))
      described_class.apply_project(@root, env: {})

      expect(lock.fetch("applied_templates")).to eq("settings.yml" => yaml(%w[ruby jruby]).split("\n", -1))
    end

    it "reports a file its parser rejects, with a remembered template too" do
      configure("settings.yml")
      apply("settings.yml", yaml(%w[ruby]))
      write("settings.yml", "engines: [\n")
      write("template/settings.yml.example", yaml(%w[ruby jruby]))

      expect { described_class.apply_project(@root, env: {}) }.to raise_error(ArgumentError, /settings\.yml/)
      expect(read("settings.yml")).to eq("engines: [\n")
    end

    it "does not restore a remembered file the project emptied" do
      configure("settings.yml")
      apply("settings.yml", "a: 1\nb: 2\n")
      write("settings.yml", "")

      expect(apply("settings.yml", "a: 1\nb: 2\nc: 3\n")).to eq("c: 3\n")
    end

    it "respects add_template_only_nodes: false across repeated template revisions" do
      configure("settings.yml", "preference: destination\n    add_template_only_nodes: false")
      write("settings.yml", "a: 1\n")

      expect(apply("settings.yml", "a: 1\nb: 2\n")).to eq("a: 1\n")
      expect(apply("settings.yml", "a: 1\nb: 2\nc: 3\n")).to eq("a: 1\n")
    end

    it "retains legacy config_defaults until the config template is recorded" do
      configure("settings.yml")
      write(".structuredmerge/kettle-jem.lock", YAML.dump(
        "version" => 1,
        "template_state" => {"config_defaults" => {"patterns" => ["old"]}},
        "files" => {}
      ))
      apply("settings.yml", yaml(%w[ruby]))

      expect(lock.dig("template_state", "config_defaults")).to eq("patterns" => ["old"])
    end
  end
end
