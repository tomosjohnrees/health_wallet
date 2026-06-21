require "test_helper"

class LabResultImportsControllerTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  def upload
    fixture_file_upload("sample_hl7.txt", "text/plain")
  end

  test "should get index" do
    get lab_result_imports_url
    assert_response :success
  end

  test "should get new" do
    get new_lab_result_import_url
    assert_response :success
  end

  test "create stores the uploaded file and enqueues the import job" do
    assert_enqueued_with(job: LabResultImportJob) do
      post lab_result_imports_url, params: { file: upload }
    end

    import = LabResultImport.last
    assert_equal "sample_hl7.txt", import.original_filename
    assert_redirected_to lab_result_import_url(import)
  end

  test "create without a file re-renders the form" do
    post lab_result_imports_url, params: {}
    assert_response :unprocessable_entity
  end

  test "should show import" do
    import = LabResultImport.create!(original_filename: "sample_hl7.txt", content: "x")
    get lab_result_import_url(import)
    assert_response :success
  end
end
