# frozen_string_literal: true

RSpec.describe Kettle::Jem, "coverage bootstrap template behavior" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  it "exposes strict coverage as an opt-in in generated project configuration" do
    template_root = File.expand_path("../../lib/kettle/jem/templates", __dir__)
    mise_template = File.read(File.join(template_root, "mise.toml.example"))
    workflow_template = File.read(File.join(template_root, ".github/workflows/coverage.yml.example"))
    contributing_template = File.read(File.join(template_root, "CONTRIBUTING.md.example"))

    expect(mise_template).to include('K_SOUP_COV_MIN_STRICT = "false"')
    expect(workflow_template).to include("K_SOUP_COV_MIN_STRICT: false")
    expect(contributing_template).to include("K_SOUP_COV_MIN_STRICT")
  end

  it "disables hard coverage gates for monorepo subgem mise templates" do
    recipe = {target_path: "mise.toml"}
    template = <<~TOML
      [env]
      K_SOUP_COV_MIN_BRANCH = "76"
      K_SOUP_COV_MIN_HARD = "true"
      K_SOUP_COV_MIN_LINE = "92"
    TOML
    destination = <<~TOML
      [env]
      K_SOUP_COV_MIN_BRANCH = "64"
      K_SOUP_COV_MIN_HARD = "true"
      K_SOUP_COV_MIN_LINE = "90"
    TOML

    output = described_class.send(
      :preserve_mise_project_settings,
      recipe,
      template,
      destination,
      project_root: "",
      facts: {template_profile: "monorepo-subgem-package"}
    )

    expect(output).to include('K_SOUP_COV_MIN_BRANCH = "64"')
    expect(output).to include('K_SOUP_COV_MIN_HARD = "false"')
    expect(output).to include('K_SOUP_COV_MIN_LINE = "90"')
  end

  it "removes obsolete SimpleCov setup calls from .simplecov while preserving local config" do
    content = <<~RUBY
      # kettle-jem:freeze
      # local coverage note
      # kettle-jem:unfreeze
      require "kettle-soup-cover"
      require "kettle/soup/cover/config"

      SimpleCov.configure do
        track_files "lib/**/*.rb"
        custom_setting "kept"
      end

      SimpleCov.start do
        # GemMine is test infrastructure, not library code.
        add_filter "gem_mine"
        track_files "lib/**/*.rb"
        track_files "exe/*.rb"
      end

      custom_after_config
    RUBY

    output = described_class.send(:normalize_simplecov_template_source, content)

    expect(output).to include("# local coverage note")
    expect(output).to include("SimpleCov.configure do")
    expect(output).to include('track_files "lib/**/*.rb"')
    expect(output).to include('custom_setting "kept"')
    expect(output).to include('add_filter "gem_mine"')
    expect(output).to include("# GemMine is test infrastructure, not library code.")
    expect(output).to include("custom_after_config")
    expect(output).not_to include('require "kettle-soup-cover"')
    expect(output).not_to include('require "kettle/soup/cover/config"')
    expect(output).not_to include("SimpleCov.start")
    expect(output).to include("track_files")
  end

  it "removes repeated generated SimpleCov usage guidance" do
    guidance = <<~RUBY
      # To get coverage
      # On Local, default (HTML) output coverage is turned on with Ruby 2.7+:
      #   bundle exec rspec spec
    RUBY
    content = <<~RUBY
      # local coverage note

      #{guidance}
      #{guidance}
      SimpleCov.configure do
        cover "lib/**/*.rb"
      end
    RUBY

    output = described_class.send(:normalize_simplecov_template_source, content)

    expect(output.scan("# To get coverage").size).to eq(1)
    expect(output).to include("# local coverage note")
    expect(output).to include('cover "lib/**/*.rb"')
  end

  it "canonicalizes legacy SimpleCov coverage capability probes before merging" do
    content = <<~RUBY
      SimpleCov.configure do
        if SimpleCov::Configuration.instance_methods.include?(:cover)
          cover "lib/**/*.rb"
        else
          track_files "lib/**/*.rb"
        end
      end
    RUBY

    output = described_class.send(:normalize_simplecov_template_source, content)

    expect(output).to include("SimpleCov::Configuration.method_defined?(:cover)")
    expect(output).not_to include("SimpleCov::Configuration.instance_methods.include?(:cover)")
  end

  it "deduplicates repeated SimpleCov coverage capability branches while keeping custom configuration" do
    content = <<~RUBY
      SimpleCov.configure do
        if SimpleCov::Configuration.instance_methods.include?(:cover)
          cover "lib/**/*.rb", "lib/**/*.rake", "exe/*.rb"
        else
          track_files "{lib/**/*.rb,lib/**/*.rake,exe/*.rb}"
        end
        if SimpleCov::Configuration.method_defined?(:cover)
          cover "lib/**/*.rb", "lib/**/*.rake", "exe/*.rb"
        else
          track_files "{lib/**/*.rb,lib/**/*.rake,exe/*.rb}"
        end
        add_filter "spec/"
      end
    RUBY

    output = described_class.send(:normalize_simplecov_template_source, content)

    expect(output.scan("SimpleCov::Configuration.method_defined?(:cover)").size).to eq(1)
    expect(output).not_to include("SimpleCov::Configuration.instance_methods.include?(:cover)")
    expect(output).to include('add_filter "spec/"')
  end

  it "merges .simplecov idempotently across repeated installs without duplicating SimpleCov.configure branches" do
    template = File.read(File.join(described_class::PACKAGED_TEMPLATE_ROOT, ".simplecov.example"))
      .gsub("{KJ|FREEZE_TOKEN}", "kettle-jem")
      .gsub("{KJ|GEM_NAME}", "example")
    legacy_destination = template.sub(
      "SimpleCov::Configuration.method_defined?(:cover)",
      "SimpleCov::Configuration.instance_methods.include?(:cover)"
    )
    recipe = {
      target_path: ".simplecov",
      template_preference: {
        preference: "template",
        add_template_only_nodes: true,
        freeze_token: "kettle-jem"
      }
    }

    first_pass = described_class.send(
      :merge_config_template_source,
      recipe,
      template,
      legacy_destination,
      facts: {}
    )
    second_pass = described_class.send(
      :merge_config_template_source,
      recipe,
      template,
      first_pass,
      facts: {}
    )
    third_pass = described_class.send(
      :merge_config_template_source,
      recipe,
      template,
      second_pass,
      facts: {}
    )

    expect(first_pass.scan("SimpleCov::Configuration.method_defined?(:cover)").size).to eq(1)
    expect(first_pass).not_to include("SimpleCov::Configuration.instance_methods.include?(:cover)")
    expect(second_pass).to eq(first_pass)
    expect(third_pass).to eq(first_pass)
  end

  it "keeps a configured .simplecov keep_destination during config sync" do
    content = <<~YAML
      defaults:
        preference: "template"
      files:
        AGENTS.md:
          strategy: accept_template
        .simplecov:
          strategy: keep_destination
        Rakefile:
          strategy: accept_template
    YAML

    output = described_class.send(:sync_kettle_config_env_overrides, content, {})

    expect(output).to include("AGENTS.md:")
    expect(output).to include("Rakefile:")
    expect(output).to include(".simplecov:")
  end

  it "resolves flat and nested files: keys for nested paths" do
    flat = {"files" => {"spec/spec_helper.rb" => {"strategy" => "keep_destination"}}}
    nested = {"files" => {"spec" => {"spec_helper.rb" => {"strategy" => "keep_destination"}}}}

    [flat, nested].each do |config|
      expect(described_class.send(:template_strategy_config, config, "spec/spec_helper.rb")).to eq(strategy: :keep_destination)
    end
  end

  it "normalizes stale spec helper SimpleCov bootstrap without dropping local wiring" do
    content = <<~RUBY
      # frozen_string_literal: true

      require_relative "support/local"

      begin
        require "kettle-soup-cover"
        if Kettle::Soup::Cover::DO_COV
          require "simplecov"
          SimpleCov.start
        end
        require "simplecov" if Kettle::Soup::Cover::DO_COV # `.simplecov` is run here!
      rescue LoadError => error
        raise error unless error.message.include?("kettle")
      end

      require "kettle/test/rspec"
      require "example"
    RUBY

    output = described_class.send(:normalize_spec_helper_simplecov_template_source, content)

    expect(output).to include('require_relative "support/local"')
    expect(output.scan('require "simplecov"').size).to eq(1)
    expect(output.index('require "simplecov"')).to be < output.index('require "kettle/soup/cover/config"')
    expect(output.index('require "kettle/soup/cover/config"')).to be < output.index("SimpleCov.start")
    expect(output).not_to include("`.simplecov` is run here")
  end

  it "repairs divergent RSpec block bindings without rewriting nested bindings" do
    template = <<~RUBY
      RSpec.configure do |config|
        config.expect_with :rspec do |c|
          c.syntax = :expect
        end
      end
    RUBY
    destination = <<~RUBY
      RSpec.configure do |cfg|
        cfg.expect_with :rspec do |expectations|
          c.syntax = :expect
        end
      end
    RUBY

    output = described_class.send(:normalize_spec_helper_block_bindings, destination, template)

    expect(output).to include("RSpec.configure do |config|")
    expect(output).to include("config.expect_with :rspec do |c|")
    expect(output).to include("c.syntax = :expect")
    expect(output).not_to include("|cfg|")
    expect(output).not_to include("|expectations|")
    expect(Prism.parse(output).errors).to be_empty
  end

  it "upgrades modifier-form spec helper SimpleCov bootstrap to the kettle-soup-cover startup block" do
    content = <<~RUBY
      # frozen_string_literal: true

      # For code coverage, must be required before all application / gem / library code.
      begin
        require "kettle-soup-cover"
        require "simplecov" if Kettle::Soup::Cover::DO_COV # `.simplecov` is run here!
      rescue LoadError => error
        raise error unless error.message.include?("kettle")
      end

      require "active_record"
      require "example"
    RUBY

    output = described_class.send(:normalize_spec_helper_simplecov_template_source, content)

    expect(output).to include('require "kettle-soup-cover"')
    expect(output).to include("if Kettle::Soup::Cover::DO_COV")
    expect(output).to include('require "simplecov" # Loads project-local .simplecov.')
    expect(output).to include('require "kettle/soup/cover/config"')
    expect(output).to include("SimpleCov.start")
    expect(output.index('require "kettle/soup/cover/config"')).to be < output.index("SimpleCov.start")
    expect(output.index("SimpleCov.start")).to be < output.index('require "active_record"')
    expect(output).not_to include("`.simplecov` is run here")
  end

  it "honors keep_destination for SimpleCov bootstrap files instead of migrating them" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-simplecov-migration", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".structuredmerge/kettle-jem.yml" => <<~YAML,
          project_emoji: 🧪
          templates:
            root: packaged
            apply: true
            entries:
              - .structuredmerge/kettle-jem.yml
              - .simplecov
              - spec/spec_helper.rb
          rubygems:
            entrypoint_require: "example"
            namespace: "Example"
          files:
            .simplecov:
              strategy: keep_destination
            spec/spec_helper.rb:
              strategy: keep_destination
        YAML
        ".simplecov" => <<~RUBY,
          require "kettle-soup-cover"
          require "kettle/soup/cover/config"

          SimpleCov.start do
            track_files "lib/**/*.rb"
          end
        RUBY
        "spec/spec_helper.rb" => <<~RUBY
          # frozen_string_literal: true

          begin
            require "kettle-soup-cover"
            if Kettle::Soup::Cover::DO_COV
              require "simplecov"
              SimpleCov.start
            end
            require "simplecov" if Kettle::Soup::Cover::DO_COV # `.simplecov` is run here!
          rescue LoadError => error
            raise error unless error.message.include?("kettle")
          end

          require "example"
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      simplecov = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == ".simplecov" }
      spec_helper = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "spec/spec_helper.rb" }
      kettle_config = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == ".structuredmerge/kettle-jem.yml" }

      expect(simplecov).to be_nil.or(satisfy { |report| report.fetch(:final_content) == File.read(File.join(root, ".simplecov")) })
      expect(File.read(File.join(root, ".simplecov"))).to include('require "kettle-soup-cover"', "SimpleCov.start do")
      expect(spec_helper).to be_nil.or(satisfy { |report| report.fetch(:final_content) == File.read(File.join(root, "spec/spec_helper.rb")) })
      expect(File.read(File.join(root, "spec/spec_helper.rb")).scan('require "simplecov"').size).to eq(2)
      expect(kettle_config.fetch(:final_content)).to include(".simplecov:", "spec/spec_helper.rb:")
    end
  end

  it "migrates existing SimpleCov bootstrap files for monorepo package profiles that omit harness entries" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-smorg-rb-simplecov-migration", tmp_root) do |root|
      write_tree(root, {
        "smorg-rb.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "smorg-rb"
            spec.summary = "Example gem"
            spec.licenses = ["AGPL-3.0-only", "PolyForm-Small-Business-1.0.0"]
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".structuredmerge/kettle-jem.yml" => <<~YAML,
          project_emoji: 💎
          templates:
            root: packaged
            apply: true
            profile: monorepo-subgem-package
            entries:
              - README.md
              - source: gem.gemspec
                target: smorg-rb.gemspec
              - Gemfile
          defaults:
            preference: "template"
            add_template_only_nodes: true
            freeze_token: "kettle-jem"
          rubygems:
            namespace: Smorg::RB
          files:
            README.md:
              strategy: merge
            smorg-rb.gemspec:
              strategy: keep_destination
        YAML
        ".simplecov" => <<~RUBY,
          require 'kettle/soup/cover/config'

          SimpleCov.start do
            track_files 'lib/**/*.rb'
            track_files 'lib/**/*.rake'
            track_files 'exe/*.rb'
          end
        RUBY
        "spec/spec_helper.rb" => <<~RUBY
          # frozen_string_literal: true

          begin
            require 'kettle-soup-cover'
            require 'simplecov' if Kettle::Soup::Cover::DO_COV # `.simplecov` is run here!
          rescue LoadError => e
            raise e unless e.message.include?('kettle')
          end

          require 'smorg/rb'
        RUBY
      })

      apply = described_class.apply_project(root, env: {}, run_options: {accept: true})
      simplecov = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == ".simplecov" }
      spec_helper = apply.fetch(:recipe_reports).find { |candidate| candidate.fetch(:relative_path) == "spec/spec_helper.rb" }

      expect(simplecov).not_to be_nil
      expect(spec_helper).not_to be_nil
      expect(simplecov.fetch(:final_content)).to include('cover "lib/**/*.rb", "lib/**/*.rake", "exe/*.rb"')
      expect(simplecov.fetch(:final_content)).to include('track_files "{lib/**/*.rb,lib/**/*.rake,exe/*.rb}"')
      expect(simplecov.fetch(:final_content)).not_to include("SimpleCov.start")
      expect(simplecov.fetch(:final_content)).to include("track_files")
      expect(spec_helper.fetch(:final_content)).to include('require "simplecov"')
      expect(spec_helper.fetch(:final_content)).to include('require "kettle/soup/cover/config"')
      expect(spec_helper.fetch(:final_content)).to include("SimpleCov.start")
      expect(spec_helper.fetch(:final_content)).not_to include("require 'kettle-soup-cover'")
      expect(spec_helper.fetch(:final_content)).not_to include("`.simplecov` is run here")
    end
  end
end
