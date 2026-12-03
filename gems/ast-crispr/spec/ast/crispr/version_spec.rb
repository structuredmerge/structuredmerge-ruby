# frozen_string_literal: true

require "anonymous_loader"
require "ast-crispr"
RSpec.describe Ast::Crispr::Version do
  it_behaves_like "a Version module", described_class

  it "executes the version file for coverage without redefining constants" do
    dir = File.expand_path("../../../lib/ast/crispr", __dir__)
    paths = %w[version.rb version_gem.rb].map { |file| File.join(dir, file) }.select { |path| File.file?(path) }
    anonymous_namespace = AnonymousLoader.load(files: paths)

    expect(anonymous_namespace::Ast::Crispr::Version::VERSION).to eq(described_class::VERSION)
  end
end
