require "test_helper"

class LabResultImportTest < ActiveSupport::TestCase
  def build(**attrs)
    LabResultImport.create!({ original_filename: "x.txt", content: "..." }.merge(attrs))
  end

  test "defaults to pending" do
    assert build.pending?
  end

  test "defaults file_format to hl7" do
    assert_equal "hl7", build.file_format
  end

  test "defaults patients_imported to zero" do
    assert_equal 0, build.patients_imported
  end

  test "defaults assessments_imported to zero" do
    assert_equal 0, build.assessments_imported
  end

  test "defaults observations_imported to zero" do
    assert_equal 0, build.observations_imported
  end

  test "defaults observations_skipped to zero" do
    assert_equal 0, build.observations_skipped
  end

  test "defaults skipped_codes to empty" do
    assert_equal [], build.skipped_codes
  end

  test "rejects an unknown status" do
    import = LabResultImport.new(status: "bogus")

    assert_not import.valid?
  end

  test "start! sets status to processing" do
    import = build(status: "pending")

    import.start!

    assert import.processing?
  end

  test "start! clears a stale error_message" do
    import = build(error_message: "stale")

    import.start!

    assert_nil import.error_message
  end

  test "complete! sets status to completed" do
    import = build(status: "processing")

    import.complete!

    assert import.completed?
  end

  test "complete! records patients_imported" do
    import = build(status: "processing")

    import.complete!(patients_imported: 3)

    assert_equal 3, import.patients_imported
  end

  test "complete! records assessments_imported" do
    import = build(status: "processing")

    import.complete!(assessments_imported: 5)

    assert_equal 5, import.assessments_imported
  end

  test "complete! records observations_imported" do
    import = build(status: "processing")

    import.complete!(observations_imported: 12)

    assert_equal 12, import.observations_imported
  end

  test "complete! records observations_skipped" do
    import = build(status: "processing")

    import.complete!(observations_skipped: 4)

    assert_equal 4, import.observations_skipped
  end

  test "complete! records skipped_codes" do
    import = build(status: "processing")

    import.complete!(skipped_codes: %w[0000-0])

    assert_equal %w[0000-0], import.skipped_codes
  end

  test "fail! sets status to failed" do
    import = build(status: "processing")

    import.fail!("boom")

    assert import.failed?
  end

  test "fail! records the error_message" do
    import = build(status: "processing")

    import.fail!("could not parse line 2")

    assert_equal "could not parse line 2", import.error_message
  end

  test "transitions persist to the database" do
    import = build

    import.fail!("boom")

    assert import.reload.failed?
  end
end
