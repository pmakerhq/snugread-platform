# Throwaway library root and external roots for specs tagged :library_roots.
RSpec.shared_context "with library roots" do
  let(:roots_dir) { Pathname(Dir.mktmpdir("snugread-libraries")).realpath }
  let(:library_root) { roots_dir.join("library") }
  let(:external_root) { roots_dir.join("books").tap(&:mkpath) }

  before do
    allow(Library).to receive_messages(managed_root: library_root, external_roots: [ external_root ],
                                       protected_roots: [ roots_dir.join("backups"), roots_dir.join("images"), roots_dir.join("cache") ])
  end

  after { FileUtils.chmod_R(0o755, roots_dir) && FileUtils.rm_rf(roots_dir) }
end

RSpec.configure { |config| config.include_context "with library roots", :library_roots }
