require "rails_helper"
require "rake"

# rubocop:disable RSpec/DescribeClass
RSpec.describe "snugread:backup rake tasks", :backup_root do
  let(:original) { tmp_dir.join("lib/book.epub").tap { |f| f.dirname.mkpath; f.binwrite("content") } }

  before do
    Rails.application.load_tasks unless Rake::Task.task_defined?("snugread:backup:restore_file")
    Rake::Task.tasks.grep(/snugread:backup/).each(&:reenable)
  end

  it "restores a file by id without overwriting" do
    record = FileBackups.stash!(original)
    original.binwrite("newer")

    expect { Rake::Task["snugread:backup:restore_file"].invoke(record.id.to_s) }.to output(/Restored to .*\(restored\)/).to_stdout

    expect(original.read).to eq("newer")
    expect(record.reload.restored_at).to be_present
  end

  it "lists backups" do
    record = FileBackups.stash!(original)
    expect { Rake::Task["snugread:backup:list_files"].invoke("5") }.to output(/#{record.id}\t.*removed/).to_stdout
  end
end
# rubocop:enable RSpec/DescribeClass
