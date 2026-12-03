# frozen_string_literal: true

require "spec_helper"
require "anonymous_loader"
require "bash-merge"

RSpec.describe Bash::Merge::Version do
  it_behaves_like "a Version module", described_class

  describe "VERSION" do
    it "is a string" do
      expect(Bash::Merge::VERSION).to be_a(String)
    end

    it "follows semantic versioning format" do
      expect(Bash::Merge::VERSION).to match(/\A\d+\.\d+\.\d+/)
    end
  end

  it "executes the version file for coverage without redefining constants" do
    dir = File.expand_path("../../../lib/bash/merge", __dir__)
    paths = %w[version.rb version_gem.rb].map { |file| File.join(dir, file) }.select { |path| File.file?(path) }
    anonymous_namespace = AnonymousLoader.load(files: paths)

    expect(anonymous_namespace::Bash::Merge::Version::VERSION).to eq(described_class::VERSION)
  end
end
