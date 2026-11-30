# frozen_string_literal: true

# Templating a family runs many members in parallel, and every one of them runs Bundler against the same global
# git-gem checkouts. Bundler rewrites a git gem's gemspec in place after install (not atomically), so a
# `bundler/setup` that reads it at that moment sees no specification and crashes. The read succeeds moments later,
# so that failure must be retried, while a real failure must still fail the step at once.
RSpec.describe Kettle::Jem::Tasks::InstallTask, "transient Bundler races" do
  describe "steps" do
    let(:step_name) { "appraisal_generate" }
    let(:command) { ["bin/rake", "appraisal:generate"] }
    let(:project_root) { Dir.mktmpdir("kettle-jem-bundler-race") }

    after { FileUtils.rm_rf(project_root) }

    def run_step(runner)
      described_class.send(
        :run_ready_step_command,
        step_name, command, project_root: project_root, env: {}, quiet: true, command_runner: runner
      )
    end

    # Returns the scripted results in order and records every call.
    def scripted_runner(*results)
      calls = []
      runner = lambda do |cmd, chdir:, env:, quiet:|
        calls << cmd
        results.fetch([calls.size - 1, results.size - 1].min)
      end
      [runner, calls]
    end

    def failure(stderr)
      {success: false, exitstatus: 1, stdout: "", stderr: stderr}
    end

    def success
      {success: true, exitstatus: 0, stdout: "", stderr: ""}
    end

    before { allow(described_class).to receive(:sleep) }

    {
      "an unreadable git gemspec" => "[/gems/bundler/gems/rubocop-packaging-3539ba858d37/rubocop-packaging.gemspec] isn't a Gem::Specification (NilClass instead).",
      "a stub specification with no data" => "stub_specification.rb:184:in 'Gem::StubSpecification#content_address': undefined method 'content_address' for nil (NoMethodError)"
    }.each do |description, stderr|
      it "retries and then succeeds when Bundler reports #{description}" do
        runner, calls = scripted_runner(failure(stderr), success)

        result = run_step(runner)

        expect(result).to include(success: true, attempts: 2)
        expect(calls.size).to eq(2)
      end
    end

    it "does not retry a genuine failure" do
      runner, calls = scripted_runner(failure("RuboCop: 3 offenses detected"), success)

      expect { run_step(runner) }.to raise_error(Kettle::Jem::Error, /appraisal_generate failed: bin\/rake appraisal:generate\nRuboCop: 3 offenses detected/)
      expect(calls.size).to eq(1)
    end

    it "gives up after a bounded number of attempts when the race never clears" do
      stderr = "[/x/rubocop-packaging.gemspec] isn't a Gem::Specification (NilClass instead)."
      runner, calls = scripted_runner(failure(stderr))

      expect { run_step(runner) }.to raise_error(Kettle::Jem::Error, /appraisal_generate failed/)
      expect(calls.size).to eq(described_class::TRANSIENT_BUNDLER_RETRY_ATTEMPTS)
    end

    it "backs off between attempts" do
      runner, = scripted_runner(failure("isn't a Gem::Specification (NilClass instead)."), success)

      run_step(runner)

      expect(described_class).to have_received(:sleep).with(be > 0).once
    end

    it "waits out another Bundler process for tens of seconds, with growing pauses, before giving up" do
      runner, = scripted_runner(failure("isn't a Gem::Specification (NilClass instead)."))
      pauses = []
      allow(described_class).to receive(:sleep) { |seconds| pauses << seconds }

      expect { run_step(runner) }.to raise_error(Kettle::Jem::Error)

      expect(pauses.size).to eq(described_class::TRANSIENT_BUNDLER_RETRY_ATTEMPTS - 1)
      expect(pauses).to eq(pauses.sort)
      expect(pauses.last).to eq(described_class::TRANSIENT_BUNDLER_RETRY_MAX_SECONDS)
      expect(pauses.sum).to be >= 30
    end

    it "succeeds when the other Bundler process finishes after several attempts" do
      stderr = "[/x/rubocop-packaging.gemspec] isn't a Gem::Specification (NilClass instead)."
      runner, calls = scripted_runner(failure(stderr), failure(stderr), failure(stderr), failure(stderr), success)

      expect(run_step(runner)).to include(success: true, attempts: 5)
      expect(calls.size).to eq(5)
    end
  end

  # The probes that decide whether a step runs at all must not mistake a transient race for "nothing to do": that
  # would silently skip a step and leave the template incomplete.
  describe "probes" do
    let(:race) { "[/x/rubocop-packaging.gemspec] isn't a Gem::Specification (NilClass instead)." }
    let(:ok) { instance_double(Process::Status, success?: true) }
    let(:bad) { instance_double(Process::Status, success?: false) }

    before { allow(described_class).to receive(:sleep) }

    def stub_captures(*results)
      calls = []
      allow(Open3).to receive(:capture3) do |*_args, **_opts|
        calls << true
        results.fetch([calls.size - 1, results.size - 1].min)
      end
      calls
    end

    it "keeps asking whether a rake task exists until the race clears, instead of reporting it missing" do
      calls = stub_captures(["", race, bad], ["appraisal:generate  # Generate\n", "", ok])

      expect(described_class.send(:rake_task_available?, Dir.pwd, "appraisal:generate", env: {})).to be(true)
      expect(calls.size).to eq(2)
    end

    it "reports a task missing straight away when the probe fails for another reason" do
      calls = stub_captures(["", "rake aborted!", bad])

      expect(described_class.send(:rake_task_available?, Dir.pwd, "appraisal:generate", env: {})).to be(false)
      expect(calls.size).to eq(1)
    end

    it "retries `bundle list` through the race when choosing binstubs" do
      calls = stub_captures(["", race, bad], ["rake\nrspec-core\nnot-curated\n", "", ok])

      expect(described_class.send(:curated_binstub_gems_in_bundle, Dir.pwd, env: {})).to eq(%w[rake rspec-core])
      expect(calls.size).to eq(2)
    end

    it "retries `bundle list` through the race when asking whether a gem is bundled" do
      calls = stub_captures(["", race, bad], ["rake\n", "", ok])

      expect(described_class.send(:bundle_includes_gem?, Dir.pwd, "kettle-drift", env: {})).to be(false)
      expect(calls.size).to eq(2)
    end
  end
end
