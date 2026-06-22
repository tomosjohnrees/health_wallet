require "application_system_test_case"

class LabResultImportsTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper

  test "uploading a lab result file imports the observations" do
    visit new_lab_result_import_url

    attach_file "Lab result file", file_fixture("sample_hl7_utf8.txt").to_s
    click_on "Upload"

    assert_text "sample_hl7_utf8.txt"

    perform_enqueued_jobs
    visit current_path

    assert_text "Completed"
    assert_equal "2", find("dt", text: "Observations imported").sibling("dd").text
  end
end
