module Api
  module V1
    class PromptAttachmentsController < BaseController
      before_action :set_prompt, only: %i[create destroy]

      def index
        cache_key = "prompts/#{params[:id]}/attachments/index/host=#{request.base_url}"
        render_cached_json(cache_key) do
          prompt = Prompt.find(params[:id])
          {
            attachments: prompt.files.map { |file| attachment_json(file) }
          }
        end
      end

      def create
        if params[:files].blank?
          return render_error("No files provided for attachment", status: :bad_request)
        end

        @prompt.files.attach(params[:files])

        render json: {
          status: "ok",
          attachments: @prompt.files.map { |file| attachment_json(file) }
        }, status: :created
      end

      def destroy
        attachment = @prompt.files.find(params[:attachment_id])
        attachment.purge

        render json: {
          status: "ok",
          message: "Attachment removed successfully"
        }
      end

      private

      def set_prompt
        @prompt = Prompt.find(params[:id])
      end
    end
  end
end
