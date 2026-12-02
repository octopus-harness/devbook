module Api
  module V1
    class ProjectsController < BaseController
      before_action :set_project, only: %i[update destroy]

      def index
        cache_key = "projects/index/q=#{params[:q].to_s.strip}/limit=#{params[:limit]}/offset=#{params[:offset]}"
        render_cached_json(cache_key) do
          scope = Project.order(:name)
          if params[:q].present?
            query = "%#{ActiveRecord::Base.sanitize_sql_like(params[:q].to_s.strip)}%"
            scope = scope.where("name ILIKE :q OR description ILIKE :q", q: query)
          end

          paginated_projects, meta = paginate_scope(scope)
          {
            projects: paginated_projects.map { |project| project_json(project) },
            meta: meta
          }
        end
      end

      def show
        render_cached_json("projects/show/#{params[:id]}") do
          project = Project.find(params[:id])
          project_json(project, include_prompts: true)
        end
      end

      def create
        project = Project.new(project_params)
        if project.save
          render json: project_json(project), status: :created
        else
          render_error("Validation failed", status: :unprocessable_entity, details: project.errors.full_messages)
        end
      end

      def update
        if @project.update(project_params)
          render json: project_json(@project)
        else
          render_error("Validation failed", status: :unprocessable_entity, details: @project.errors.full_messages)
        end
      end

      def destroy
        @project.destroy
        render json: { status: "ok", message: "Project deleted successfully" }
      end

      private

      def set_project
        @project = Project.find(params[:id])
      end

      def project_params
        payload = params[:project].is_a?(ActionController::Parameters) ? params[:project] : params
        payload.permit(:name, :description)
      end
    end
  end
end
