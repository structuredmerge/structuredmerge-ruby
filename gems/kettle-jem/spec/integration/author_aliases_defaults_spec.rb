# frozen_string_literal: true

RSpec.describe Kettle::Jem, "author alias defaults" do
  it "applies packaged template aliases when the project config predates them" do
    aliases = described_class.send(:author_aliases, {"machine_users" => ["autobolt"]})

    expect(described_class.send(:canonical_author_name, "|7eter l-|. l3oling", aliases)).to eq("Peter H. Boling")
    expect(described_class.send(:canonical_author_name, "Erik Michaels-Ober", aliases)).to eq("Erik Berlin")
  end

  it "lets project aliases override packaged defaults" do
    aliases = described_class.send(:author_aliases, {"author_aliases" => {"pboling" => "P. Boling"}})

    expect(described_class.send(:canonical_author_name, "pboling", aliases)).to eq("P. Boling")
  end
end
