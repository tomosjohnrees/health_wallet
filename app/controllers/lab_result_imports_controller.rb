class LabResultImportsController < ApplicationController
  def index
    @imports = LabResultImport.all.order(created_at: :desc)
  end

  def show
    @import = LabResultImport.find(params[:id])
  end

  def new
    @import = LabResultImport.new
  end

  def create
    @import = LabResultImport.new(file: params[:file])

    if @import.save
      LabResultImportJob.perform_later(@import.id.to_s)
      redirect_to lab_result_import_path(@import), notice: "Upload received. Your file is being imported."
    else
      render :new, status: :unprocessable_entity
    end
  end
end
