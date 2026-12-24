# frozen_string_literal: true

require "bundler"
require "fileutils"
require "open3"
require "pathname"
require "rubygems/package"
require "tmpdir"

module Smorg
  module RB
    module Impact
      # Analyzes every gem upgrade in a Gemfile.lock diff or `bundle outdated`
      # output by resolving each gem's before/after sources (without installing
      # or executing gem code), scanning only its `require_paths`, and running
      # {Ast::Merge::Impact.analyze} against the consumer once per upgrade.
      module Lockfile
        KNOWN_LIMITS = [
          "Transitive upgrades: v1 checks app-to-gem calls only; calls from one upgraded gem into another are not analyzed.",
          "Native extensions: C/native extension code is not analyzed; gems with native extensions stay UNKNOWN.",
          "Git and path sources: out of scope for v1 and reported as UNKNOWN."
        ].freeze

        # What a gem name from a lockfile may look like before it becomes part
        # of a path or a command line. RubyGems accepts no others.
        GEM_NAME = /\A[A-Za-z0-9_][A-Za-z0-9_.-]*\z/

        # Compiled code a prebuilt gem ships. Such a gem lists no extensions.
        COMPILED_FILES = "**/*.{so,bundle,dll,dylib}"

        VERDICT_SEVERITY = {
          safe: 0,
          behavioral: 1,
          unknown: 2,
          breaking: 3
        }.freeze

        OUTDATED_LINE_PATTERN = /\A(\S+)\s+\(newest\s+([^,\s)]+),\s+installed\s+([^,\s)]+)/

        Upgrade = Data.define(:name, :before, :after, :source_kind, :source_uri) do
          def to_h
            {
              name: name,
              before: before,
              after: after,
              source: source_kind.to_s
            }
          end
        end

        MaterializedGem = Data.define(:root, :require_paths, :native_extension)

        GemResult = Data.define(:upgrade, :status, :verdict, :strict_verdict, :native_extension, :note, :report) do
          def to_h
            base = upgrade.to_h.merge(
              status: status.to_s,
              verdict: verdict.to_s.upcase,
              strict_verdict: strict_verdict.to_s.upcase,
              native_extension: native_extension
            )
            base[:note] = note if note
            base[:report] = report.to_h if report
            base
          end
        end

        BatchReport = Data.define(:mode, :verdict, :strict_verdict, :results, :limits) do
          def exit_code(strict: false)
            Ast::Merge::Impact::EXIT_CODES.fetch(strict ? strict_verdict : verdict)
          end

          def summary
            counts = results.group_by(&:verdict).transform_values(&:size)
            parts = %i[breaking unknown behavioral safe].filter_map do |level|
              count = counts[level]
              "#{count} #{level.to_s.upcase}" if count&.positive?
            end
            return "no gem upgrades found" if parts.empty?

            "#{results.size} gem upgrade(s): #{parts.join(", ")}"
          end

          def to_h
            {
              mode: mode.to_s,
              verdict: verdict.to_s.upcase,
              strict_verdict: strict_verdict.to_s.upcase,
              summary: summary,
              limits: limits,
              gems: results.map(&:to_h)
            }
          end
        end

        module_function

        def parse_lockfile(path)
          lockfile = Pathname.new(path.to_s)
          raise ArgumentError, "lockfile does not exist: #{lockfile}" unless lockfile.file?

          parser = Bundler::LockfileParser.new(lockfile.read)
          specs = {}
          parser.specs.each do |spec|
            kind, uri = classify_source(spec.source)
            specs[spec.name] ||= {
              version: spec.version.to_s,
              source_kind: kind,
              source_uri: uri
            }
          end
          specs
        end

        def diff_lockfiles(before_path, after_path)
          before_specs = parse_lockfile(before_path)
          after_specs = parse_lockfile(after_path)

          upgrades = []
          after_specs.each do |name, after_info|
            before_info = before_specs[name]
            next unless before_info
            next if before_info[:version] == after_info[:version]

            source_kind = (before_info[:source_kind] == :rubygems && after_info[:source_kind] == :rubygems) ? :rubygems : non_rubygems_kind(before_info, after_info)
            upgrades << Upgrade.new(
              name: name,
              before: before_info[:version],
              after: after_info[:version],
              source_kind: source_kind,
              source_uri: after_info[:source_uri] || before_info[:source_uri]
            )
          end
          upgrades.sort_by(&:name)
        end

        def parse_outdated(output, lockfile_specs: {})
          upgrades = []
          output.to_s.each_line do |line|
            match = OUTDATED_LINE_PATTERN.match(line.strip)
            next unless match

            name, newest, installed = match.captures
            next if newest == installed

            spec_info = lockfile_specs[name] || {source_kind: :rubygems, source_uri: nil}
            upgrades << Upgrade.new(
              name: name,
              before: installed,
              after: newest,
              source_kind: spec_info[:source_kind],
              source_uri: spec_info[:source_uri]
            )
          end
          upgrades.sort_by(&:name)
        end

        def outdated_upgrades(lockfile_path:, command_runner: method(:default_capture))
          lockfile = Pathname.new(lockfile_path.to_s)
          raise ArgumentError, "lockfile does not exist: #{lockfile}" unless lockfile.file?

          lockfile_specs = parse_lockfile(lockfile)
          gemfile_path = lockfile.sub_ext("")
          env = gemfile_path.file? ? {"BUNDLE_GEMFILE" => gemfile_path.expand_path.to_s} : {}
          stdout, stderr, status = command_runner.call(
            env,
            "bundle", "outdated", "--parseable", "--filter-strict",
            chdir: lockfile.dirname.to_s
          )
          # `bundle outdated` exits 0 when up-to-date and 1 when outdated gems exist.
          exitstatus = status.respond_to?(:exitstatus) ? status.exitstatus : status.to_i
          unless [0, 1].include?(exitstatus)
            message = stderr.to_s.strip
            message = stdout.to_s.strip if message.empty?
            raise ArgumentError, "bundle outdated failed (exit #{exitstatus}): #{message}"
          end

          parse_outdated(stdout, lockfile_specs: lockfile_specs)
        end

        def analyze_lockfile_diff(before_path:, after_path:, consumer_path: nil, source_resolver: nil)
          upgrades = diff_lockfiles(before_path, after_path)
          consumer = consumer_path || File.dirname(after_path.to_s)
          analyze_upgrades(upgrades, mode: :lockfile_diff, consumer_path: consumer, source_resolver: source_resolver)
        end

        def analyze_outdated(lockfile_path:, consumer_path: nil, command_runner: method(:default_capture), source_resolver: nil)
          upgrades = outdated_upgrades(lockfile_path: lockfile_path, command_runner: command_runner)
          consumer = consumer_path || File.dirname(lockfile_path.to_s)
          analyze_upgrades(upgrades, mode: :outdated, consumer_path: consumer, source_resolver: source_resolver)
        end

        def analyze_upgrades(upgrades, mode:, consumer_path:, source_resolver: nil)
          consumer_facts = Impact.collect_facts_for_paths([consumer_path])
          resolver = source_resolver || method(:resolve_gem_source)

          results = Dir.mktmpdir("smorg-rb-impact-lockfile") do |workdir|
            upgrades.map do |upgrade|
              analyze_single_upgrade(upgrade, consumer_facts: consumer_facts, workdir: workdir, resolver: resolver)
            end
          end

          sorted = results.sort_by { |res| [-VERDICT_SEVERITY.fetch(res.verdict, 0), res.upgrade.name] }
          BatchReport.new(
            mode: mode,
            verdict: worst_verdict(sorted.map(&:verdict)),
            strict_verdict: worst_verdict(sorted.map(&:strict_verdict)),
            results: sorted,
            limits: KNOWN_LIMITS
          )
        end

        def analyze_single_upgrade(upgrade, consumer_facts:, workdir:, resolver:)
          if upgrade.source_kind != :rubygems
            return GemResult.new(
              upgrade: upgrade,
              status: :skipped,
              verdict: :unknown,
              strict_verdict: :unknown,
              native_extension: false,
              note: "#{upgrade.source_kind} source is out of scope in v1",
              report: nil
            )
          end

          unless GEM_NAME.match?(upgrade.name) && [upgrade.before, upgrade.after].all? { |version| Gem::Version.correct?(version) }
            raise ArgumentError, "invalid gem name or version: #{upgrade.name.inspect}"
          end

          before_gem = resolver.call(upgrade.name, upgrade.before, source_uri: upgrade.source_uri, workdir: File.join(workdir, "#{upgrade.name}-before"))
          after_gem = resolver.call(upgrade.name, upgrade.after, source_uri: upgrade.source_uri, workdir: File.join(workdir, "#{upgrade.name}-after"))

          if before_gem.native_extension || after_gem.native_extension
            return GemResult.new(
              upgrade: upgrade,
              status: :skipped,
              verdict: :unknown,
              strict_verdict: :unknown,
              native_extension: true,
              note: "native extension (C/native code is not analyzed)",
              report: nil
            )
          end

          before_facts = collect_gem_facts(before_gem)
          after_facts = collect_gem_facts(after_gem)
          report = Ast::Merge::Impact.analyze(
            before: before_facts,
            after: after_facts,
            consumer: consumer_facts
          )
          GemResult.new(
            upgrade: upgrade,
            status: :analyzed,
            verdict: report.verdict,
            strict_verdict: report.strict_verdict,
            native_extension: false,
            note: nil,
            report: report
          )
        rescue ArgumentError, RuntimeError, SystemCallError => e
          GemResult.new(
            upgrade: upgrade,
            status: :error,
            verdict: :unknown,
            strict_verdict: :unknown,
            native_extension: false,
            note: "could not fetch or unpack gem: #{e.message}",
            report: nil
          )
        end
        private_class_method :analyze_single_upgrade

        # Facts for the files a gem puts on `$LOAD_PATH`. Each file is named
        # relative to its own require path, as `require` names it: a gem whose
        # require path is `lib/concurrent-ruby` answers `require "concurrent"`
        # with `concurrent.rb`.
        def collect_gem_facts(materialized)
          roots = Array(materialized.require_paths).map do |rel|
            File.join(materialized.root.to_s, rel.to_s)
          end.select { |dir| File.exist?(dir) }
          roots = [materialized.root.to_s] if roots.empty?
          Impact.collect_facts_for_paths(roots)
        end

        def resolve_gem_source(name, version, source_uri:, workdir:, command_runner: method(:default_capture))
          installed = Gem::Specification.find_all_by_name(name, "= #{version}").first
          if installed && File.directory?(installed.full_gem_path)
            return MaterializedGem.new(
              root: installed.full_gem_path,
              require_paths: relative_require_paths(installed),
              native_extension: native_extension?(installed, installed.full_gem_path)
            )
          end

          FileUtils.mkdir_p(workdir)
          fetch_cmd = ["gem", "fetch", name, "-v", version]
          if source_uri && !source_uri.empty? && !default_rubygems_uri?(source_uri)
            fetch_cmd.push("--clear-sources", "--source", source_uri)
          end
          _stdout, stderr, status = command_runner.call({}, *fetch_cmd, chdir: workdir)
          unless status_success?(status)
            raise "gem fetch #{name} #{version} failed: #{stderr.to_s.strip}"
          end

          gem_file = Dir.glob(File.join(workdir, "*.gem")).first
          raise "gem fetch #{name} #{version} produced no .gem archive" unless gem_file

          spec = Gem::Package.new(gem_file).spec
          unpack_dir = File.join(workdir, "unpacked")
          FileUtils.mkdir_p(unpack_dir)
          _u_stdout, u_stderr, u_status = command_runner.call({}, "gem", "unpack", gem_file, "--target", unpack_dir, chdir: workdir)
          unless status_success?(u_status)
            raise "gem unpack #{name} #{version} failed: #{u_stderr.to_s.strip}"
          end

          unpacked_root = Dir.children(unpack_dir).map { |child| File.join(unpack_dir, child) }.find { |p| File.directory?(p) }
          raise "gem unpack #{name} #{version} produced no directory" unless unpacked_root

          MaterializedGem.new(
            root: unpacked_root,
            require_paths: relative_require_paths(spec),
            native_extension: native_extension?(spec, unpacked_root)
          )
        end

        # Whether a gem runs compiled code: it builds an extension when
        # installed, or was built for one platform and ships the result.
        def native_extension?(spec, root)
          return true if !spec.extensions.empty? || spec.platform.to_s != Gem::Platform::RUBY

          relative_require_paths(spec).any? { |path| Dir.glob(File.join(root, path, COMPILED_FILES)).any? }
        end

        def relative_require_paths(spec)
          raw = spec.respond_to?(:raw_require_paths) ? spec.raw_require_paths : spec.require_paths
          paths = Array(raw).map(&:to_s).reject { |p| p.empty? || Pathname.new(p).absolute? }
          paths.empty? ? ["lib"] : paths
        end

        def classify_source(source)
          if defined?(Bundler::Source::Git) && source.is_a?(Bundler::Source::Git)
            [:git, source.uri.to_s]
          elsif defined?(Bundler::Source::Path) && source.is_a?(Bundler::Source::Path)
            [:path, source.path.to_s]
          else
            uri = source.respond_to?(:remotes) ? source.remotes.first&.to_s : nil
            [:rubygems, uri]
          end
        end
        private_class_method :classify_source

        def non_rubygems_kind(before_info, after_info)
          return after_info[:source_kind] if after_info[:source_kind] != :rubygems

          before_info[:source_kind]
        end
        private_class_method :non_rubygems_kind

        def default_rubygems_uri?(uri)
          %w[https://rubygems.org https://rubygems.org/ http://rubygems.org http://rubygems.org/].include?(uri.to_s)
        end
        private_class_method :default_rubygems_uri?

        def worst_verdict(verdicts)
          return :safe if verdicts.empty?

          verdicts.max_by { |verdict| VERDICT_SEVERITY.fetch(verdict, 0) }
        end
        private_class_method :worst_verdict

        def status_success?(status)
          status.respond_to?(:success?) ? status.success? : status.to_i.zero?
        end
        private_class_method :status_success?

        def default_capture(env, *argv, chdir:)
          Open3.capture3(env, *argv, chdir: chdir)
        end
        private_class_method :default_capture
      end
    end
  end
end
