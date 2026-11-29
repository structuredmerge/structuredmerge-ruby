# frozen_string_literal: true

RSpec.describe Kettle::Jem, "kettle dir migrations and README sponsorship flow" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  it "migrates legacy .kettle-family.yml and .kettle-drift.lock into .kettle/ and deletes stale legacy paths" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-kettle-dir-migration", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
          end
        RUBY
        ".structuredmerge/kettle-jem.yml" => <<~YAML,
          project_emoji: "💎"
          templates:
            root: template
            apply: true
            entries:
              - README.md
        YAML
        ".kettle-family.yml" => "family:\n  name: demo\n",
        ".structuredmerge/kettle-family.yml" => "family:\n  name: stale\n",
        ".kettle-drift.lock" => "{\"a\":[]}\n",
        "template/README.md.example" => "# Example\n"
      })

      apply = described_class.apply_project(root, env: {}, run_options: {skip_drift_check: true})

      expect(File.file?(File.join(root, ".kettle", "family.yml"))).to be(true)
      expect(File.read(File.join(root, ".kettle", "family.yml"))).to include("name: demo")
      expect(File.exist?(File.join(root, ".kettle-family.yml"))).to be(false)
      expect(File.exist?(File.join(root, ".structuredmerge", "kettle-family.yml"))).to be(false)

      expect(File.file?(File.join(root, ".kettle", "drift.lock"))).to be(true)
      expect(File.read(File.join(root, ".kettle", "drift.lock"))).to eq("{\"a\":[]}\n")
      expect(File.exist?(File.join(root, ".kettle-drift.lock"))).to be(false)

      expect(apply.fetch(:kettle_dir_migrations).size).to eq(3)
      expect(apply.fetch(:changed_files)).to include(
        ".kettle-family.yml",
        ".kettle/family.yml",
        ".kettle-drift.lock",
        ".kettle/drift.lock"
      )
    end
  end

  it "exposes kettle-sponsors AST comment slots and refactored README flow in the packaged template" do
    template_path = File.expand_path("../../lib/kettle/jem/templates/README.md.example", __dir__)
    content = File.read(template_path)

    expect(content).to include("<!-- kettle-sponsors:shields:start -->")
    expect(content).to include("<!-- kettle-sponsors:shields:end -->")
    expect(content).to include("<!-- kettle-sponsors:cards:start -->")
    expect(content).to include("<!-- kettle-sponsors:cards:end -->")
    expect(content).not_to include("## 🤑 A request for help")

    shields_idx = content.index("<!-- kettle-sponsors:shields:start -->")
    synopsis_idx = content.index("## 🌻 Synopsis")
    install_idx = content.index("## ✨ Installation")
    config_idx = content.index("## ⚙️ Configuration")
    usage_idx = content.index("## 🔧 Basic Usage")
    funding_idx = content.index("## 🦷 FLOSS Funding")
    cards_idx = content.index("<!-- kettle-sponsors:cards:start -->")
    info_idx = content.index("## 💡 Info you can shake a stick at")
    rubygems_details_idx = content.index("September 2025 hostile takeover of RubyGems")

    expect(shields_idx).to be < synopsis_idx
    expect(synopsis_idx).to be < install_idx
    expect(install_idx).to be < config_idx
    expect(config_idx).to be < usage_idx
    expect(usage_idx).to be < funding_idx
    expect(funding_idx).to be < cards_idx
    expect(cards_idx).to be < info_idx
    expect(rubygems_details_idx).to be > info_idx
  end

  it "renders the packaged README cleanly preserving user sections and both sponsor AST slots" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-packaged-readme-flow", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.homepage = "https://github.com/kettle-dev/example"
            spec.licenses = ["MIT"]
            spec.required_ruby_version = ">= 3.2.0"
          end
        RUBY
        ".structuredmerge/kettle-jem.yml" => <<~YAML,
          project_emoji: "💎"
          templates:
            root: packaged
            apply: true
            entries:
              - README.md
        YAML
        "README.md" => <<~MARKDOWN
          # 💎 Example

          ## 🌻 Synopsis

          Custom user synopsis.

          ## ⚙️ Configuration

          Custom user configuration.

          ## 🔧 Basic Usage

          Custom user usage.
        MARKDOWN
      })

      apply = described_class.apply_project(root, env: {}, run_options: {skip_drift_check: true})
      readme = File.read(File.join(root, "README.md"))

      expect(apply.fetch(:changed_files)).to include("README.md")
      expect(readme).to include("Custom user synopsis.")
      expect(readme).to include("Custom user configuration.")
      expect(readme).to include("Custom user usage.")
      expect(readme).to include("<!-- kettle-sponsors:shields:start -->")
      expect(readme).to include("<!-- kettle-sponsors:cards:start -->")
      expect(readme).not_to include("## 🤑 A request for help")
      expect(readme.index("## ✨ Installation")).to be < readme.index("## ⚙️ Configuration")
      expect(readme.index("## 🦷 FLOSS Funding")).to be < readme.index("## 💡 Info you can shake a stick at")
    end
  end
end
