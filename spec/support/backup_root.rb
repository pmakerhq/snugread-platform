# Points the backup root at a throwaway directory for specs tagged :backup_root.
RSpec.shared_context "with backup root" do
  let(:tmp_dir) { Pathname(Dir.mktmpdir("snugread-spec")) }
  let(:backup_root) { tmp_dir.join("backups") }

  before { allow(FileBackups).to receive(:root).and_return(backup_root) }
  after { FileUtils.rm_rf(tmp_dir) }
end

RSpec.configure { |config| config.include_context "with backup root", :backup_root }
