# frozen_string_literal: true

RSpec.describe Kettle::Jem, "x_std_libs sweep reference-closure guard" do
  include_context "with isolated kettle-jem environment"
  include_context "with kettle-jem fixture contracts"

  let(:version_split_loader) do
    <<~RUBY
      ### Std Lib Extracted Gems
      ruby_version = Gem::Version.new(RUBY_VERSION)

      if ruby_version >= Gem::Version.new("4.0")
        eval_gemfile "x_std_libs/r4/libs.gemfile"
      elsif ruby_version >= Gem::Version.new("3.2")
        eval_gemfile "x_std_libs/r3/libs.gemfile"
      elsif ruby_version >= Gem::Version.new("3.1")
        eval_gemfile "x_std_libs/r3.1/libs.gemfile"
      else
        eval_gemfile "x_std_libs/r2/libs.gemfile"
      end
    RUBY
  end
  # A Ruby 4.0+ test floor makes every bucket below r4 irrelevant to the sweep,
  # which is what deleted the referenced r2/r3/r3.1 variants in the 7.1.41
  # family-wide incident while the committed loaders still branched to them.
  let(:min_ruby_4_config) { {"ruby" => {"test_minimum" => "4.0"}} }

  def write_member_gemfile_tree(root, loader:)
    write_tree(root, {
      "example.gemspec" => <<~RUBY,
        Gem::Specification.new do |spec|
          spec.name = "example"
          spec.summary = "Example gem"
          spec.required_ruby_version = ">= 3.1"
        end
      RUBY
      ".kettle-jem.yml" => <<~YAML,
        templates:
          root: packaged
          apply: true
          entries:
            - gemfiles/modular/x_std_libs.gemfile
            - gemfiles/modular/x_std_libs/r2/libs.gemfile
            - gemfiles/modular/x_std_libs/r3/libs.gemfile
            - gemfiles/modular/x_std_libs/r3.1/libs.gemfile
            - gemfiles/modular/x_std_libs/r4/libs.gemfile
            - gemfiles/modular/erb/r2/v3.0.gemfile
            - gemfiles/modular/erb/r3/v5.0.gemfile
            - gemfiles/modular/erb/r3.1/v4.0.gemfile
            - gemfiles/modular/erb/r4/v5.0.gemfile
            - gemfiles/modular/mutex_m/r3/v0.3.gemfile
      YAML
      "Gemfile" => <<~RUBY,
        eval_gemfile "gemfiles/modular/x_std_libs.gemfile"
      RUBY
      "gemfiles/modular/x_std_libs.gemfile" => loader,
      "gemfiles/modular/x_std_libs/r4/libs.gemfile" => <<~RUBY,
        eval_gemfile "../../erb/r4/v5.0.gemfile"
      RUBY
      "gemfiles/modular/x_std_libs/r3/libs.gemfile" => <<~RUBY,
        eval_gemfile "../../erb/r3/v5.0.gemfile"
        eval_gemfile "../../mutex_m/r3/v0.3.gemfile"
      RUBY
      "gemfiles/modular/x_std_libs/r3.1/libs.gemfile" => <<~RUBY,
        eval_gemfile "../../erb/r3.1/v4.0.gemfile"
      RUBY
      "gemfiles/modular/x_std_libs/r2/libs.gemfile" => <<~RUBY,
        eval_gemfile "../../erb/r2/v3.0.gemfile"
      RUBY
      "gemfiles/modular/erb/r4/v5.0.gemfile" => %(gem "erb", "~> 6.0"   # ruby >= 4.0\n),
      "gemfiles/modular/erb/r3/v5.0.gemfile" => %(gem "erb", "~> 6.0", ">= 6.0.7"   # ruby >= 3.2.0\n),
      "gemfiles/modular/erb/r3.1/v4.0.gemfile" => %(gem "erb", "~> 4.0", ">= 4.0.4"   # ruby >= 3.1.0\n),
      "gemfiles/modular/erb/r2/v3.0.gemfile" => %(gem "erb", "~> 3.0"   # ruby < 3.1\n),
      "gemfiles/modular/mutex_m/r3/v0.3.gemfile" => %(gem "mutex_m", "~> 0.3.0"\n)
    })
  end

  it "keeps variant gemfiles a remaining version-split loader still references" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-x-stdlib-reference-guard", tmp_root) do |root|
      write_member_gemfile_tree(root, loader: version_split_loader)

      cleanup_paths = described_class.inactive_packaged_template_cleanup_files(root, min_ruby_4_config)
        .map { |cleanup| cleanup.fetch(:target_path) }

      expect(cleanup_paths).not_to include(
        "gemfiles/modular/x_std_libs/r3/libs.gemfile",
        "gemfiles/modular/x_std_libs/r3.1/libs.gemfile",
        "gemfiles/modular/x_std_libs/r2/libs.gemfile"
      )
      # Transitive closure: the kept r3 loader references these in turn.
      expect(cleanup_paths).not_to include(
        "gemfiles/modular/erb/r3/v5.0.gemfile",
        "gemfiles/modular/mutex_m/r3/v0.3.gemfile",
        "gemfiles/modular/erb/r3.1/v4.0.gemfile",
        "gemfiles/modular/erb/r2/v3.0.gemfile"
      )
    end
  end

  it "deletes variant gemfiles once the loader stops referencing them" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-x-stdlib-reference-drop", tmp_root) do |root|
      ruby4_only_loader = <<~RUBY
        ### Std Lib Extracted Gems
        eval_gemfile "x_std_libs/r4/libs.gemfile"
      RUBY
      write_member_gemfile_tree(root, loader: ruby4_only_loader)

      cleanup_paths = described_class.inactive_packaged_template_cleanup_files(root, min_ruby_4_config)
        .map { |cleanup| cleanup.fetch(:target_path) }

      expect(cleanup_paths).to include(
        "gemfiles/modular/x_std_libs/r3/libs.gemfile",
        "gemfiles/modular/x_std_libs/r3.1/libs.gemfile",
        "gemfiles/modular/x_std_libs/r2/libs.gemfile",
        "gemfiles/modular/erb/r3/v5.0.gemfile",
        "gemfiles/modular/mutex_m/r3/v0.3.gemfile",
        "gemfiles/modular/erb/r3.1/v4.0.gemfile",
        "gemfiles/modular/erb/r2/v3.0.gemfile"
      )
    end
  end

  it "emits no deletion recipe for loader-referenced variants in the full plan" do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-x-stdlib-reference-plan", tmp_root) do |root|
      write_member_gemfile_tree(root, loader: version_split_loader)

      plan = described_class.plan_project(root, env: {})
      deletion_reports = plan.fetch(:recipe_reports).select do |report|
        report.fetch(:metadata, {}).fetch(:delete_file, false)
      end
      deleted_paths = deletion_reports.map { |report| report.fetch(:relative_path) }

      expect(deleted_paths).not_to include(
        "gemfiles/modular/x_std_libs/r3/libs.gemfile",
        "gemfiles/modular/x_std_libs/r3.1/libs.gemfile",
        "gemfiles/modular/x_std_libs/r2/libs.gemfile",
        "gemfiles/modular/erb/r3/v5.0.gemfile",
        "gemfiles/modular/mutex_m/r3/v0.3.gemfile",
        "gemfiles/modular/erb/r3.1/v4.0.gemfile",
        "gemfiles/modular/erb/r2/v3.0.gemfile"
      )
    end
  end

  it "materializes every x_std_libs bucket and transitive stdlib gemfile referenced by the loader even on a Ruby 4.0 floor", :tslp_backed do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-x-stdlib-materialize-all", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          ruby:
            test_minimum: "4.0"
          rubygems:
            min_ruby: "4.0"
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/x_std_libs.gemfile
        YAML
        "Gemfile" => %(eval_gemfile "gemfiles/modular/x_std_libs.gemfile"\n)
      })

      described_class.apply_project(root, env: {}, run_options: {accept: true, skip_drift_check: true})

      loader_path = File.join(root, "gemfiles/modular/x_std_libs.gemfile")
      expect(File).to exist(loader_path)

      # Walk every eval_gemfile target statically (just like Dependabot does) and
      # assert the full transitive closure exists on disk.
      queue = [loader_path]
      seen = Set.new
      discovered = []
      until queue.empty?
        current = queue.shift
        next unless seen.add?(current)

        described_class.send(:gemfile_reference_targets, File.read(current), File.dirname(current)).each do |target|
          expect(File).to exist(target), "missing eval_gemfile target #{target.delete_prefix("#{root}/")} referenced by #{current.delete_prefix("#{root}/")}"
          discovered << target.delete_prefix("#{root}/")
          queue << target
        end
      end

      expect(discovered).to include(
        "gemfiles/modular/x_std_libs/r2.3/libs.gemfile",
        "gemfiles/modular/x_std_libs/r2.4/libs.gemfile",
        "gemfiles/modular/x_std_libs/r2.6/libs.gemfile",
        "gemfiles/modular/x_std_libs/r2/libs.gemfile",
        "gemfiles/modular/x_std_libs/r3.1/libs.gemfile",
        "gemfiles/modular/x_std_libs/r3/libs.gemfile",
        "gemfiles/modular/x_std_libs/r4/libs.gemfile",
        "gemfiles/modular/erb/r2.3/default.gemfile",
        "gemfiles/modular/erb/r3.1/v4.0.gemfile",
        "gemfiles/modular/mutex_m/r2.4/v0.1.gemfile",
        "gemfiles/modular/stringio/r2.4/v0.0.2.gemfile"
      )
    end
  end

  it "restores previously deleted x_std_libs bucket directories on re-template", :tslp_backed do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-x-stdlib-restore-missing", tmp_root) do |root|
      packaged_loader = File.read(File.join(described_class::PACKAGED_TEMPLATE_ROOT, "gemfiles/modular/x_std_libs.gemfile.example"))
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 3.2"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          ruby:
            test_minimum: "3.2"
          rubygems:
            min_ruby: "3.2"
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/x_std_libs.gemfile
              - gemfiles/modular/x_std_libs/r4/libs.gemfile
        YAML
        "Gemfile" => %(eval_gemfile "gemfiles/modular/x_std_libs.gemfile"\n),
        "gemfiles/modular/x_std_libs.gemfile" => packaged_loader,
        "gemfiles/modular/x_std_libs/r4/libs.gemfile" => %(eval_gemfile "../../erb/r4/v5.0.gemfile"\n)
      })

      described_class.apply_project(root, env: {}, run_options: {accept: true, skip_drift_check: true})

      %w[r2.3 r2.4 r2.6 r2 r3.1 r3 r4].each do |bucket|
        expect(File).to exist(File.join(root, "gemfiles/modular/x_std_libs/#{bucket}/libs.gemfile"))
      end
      expect(File).to exist(File.join(root, "gemfiles/modular/erb/r3.1/v4.0.gemfile"))
      expect(File).to exist(File.join(root, "gemfiles/modular/stringio/r2.4/v0.0.2.gemfile"))
    end
  end

  it "does not materialize unreferenced buckets when a keep_destination loader only references r4", :tslp_backed do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-x-stdlib-keep-destination", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML,
          ruby:
            test_minimum: "4.0"
          rubygems:
            min_ruby: "4.0"
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/x_std_libs.gemfile
              - gemfiles/modular/x_std_libs/r4/libs.gemfile
          files:
            gemfiles/modular/x_std_libs.gemfile:
              strategy: keep_destination
        YAML
        "gemfiles/modular/x_std_libs.gemfile" => %(eval_gemfile "x_std_libs/r4/libs.gemfile"\n)
      })

      described_class.apply_project(root, env: {}, run_options: {accept: true, skip_drift_check: true})

      expect(File).to exist(File.join(root, "gemfiles/modular/x_std_libs/r4/libs.gemfile"))
      expect(File).to exist(File.join(root, "gemfiles/modular/erb/r4/v5.0.gemfile"))
      expect(File).not_to exist(File.join(root, "gemfiles/modular/x_std_libs/r2.3/libs.gemfile"))
      expect(File).not_to exist(File.join(root, "gemfiles/modular/x_std_libs/r3.1/libs.gemfile"))
    end
  end

  it "materializes referenced targets for other static modular loaders (rspec.gemfile and runtime_heads.gemfile) on a Ruby 4.0 floor", :tslp_backed do
    tmp_root = File.expand_path("../tmp", __dir__)
    FileUtils.mkdir_p(tmp_root)
    Dir.mktmpdir("kettle-jem-modular-loaders-materialize-all", tmp_root) do |root|
      write_tree(root, {
        "example.gemspec" => <<~RUBY,
          Gem::Specification.new do |spec|
            spec.name = "example"
            spec.summary = "Example gem"
            spec.required_ruby_version = ">= 4.0"
          end
        RUBY
        ".kettle-jem.yml" => <<~YAML
          ruby:
            test_minimum: "4.0"
          rubygems:
            min_ruby: "4.0"
          templates:
            root: packaged
            apply: true
            entries:
              - gemfiles/modular/rspec.gemfile
              - gemfiles/modular/runtime_heads.gemfile
        YAML
      })

      described_class.apply_project(root, env: {}, run_options: {accept: true, skip_drift_check: true})

      %w[
        gemfiles/modular/rspec_junit_formatter/r2/v0.6.gemfile
        gemfiles/modular/rspec_junit_formatter/r3.2/v0.6.gemfile
        gemfiles/modular/rspec_junit_formatter/r3/v0.8.gemfile
        gemfiles/modular/rspec_junit_formatter/r4/v0.8.gemfile
        gemfiles/modular/x_std_libs/vHEAD.gemfile
        gemfiles/modular/erb/vHEAD.gemfile
        gemfiles/modular/mutex_m/vHEAD.gemfile
        gemfiles/modular/stringio/vHEAD.gemfile
        gemfiles/modular/benchmark/vHEAD.gemfile
        gemfiles/modular/cgi/vHEAD.gemfile
        gemfiles/modular/webrick/vHEAD.gemfile
      ].each do |path|
        expect(File).to exist(File.join(root, path)), "expected #{path} to be materialized"
      end
    end
  end
end
