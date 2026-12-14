# frozen_string_literal: true

module WiblioReviews
  class ReportsController < ::ApplicationController
    requires_plugin "wiblio-reviews"
    before_action :ensure_logged_in
    before_action :restrict_to_dev

    def index
      query(:index, status: params.fetch(:status, ""), before: Integer(params.fetch(:before, 0)))
    rescue ArgumentError, TypeError
      head :unprocessable_entity
    end

    def show
      query(:show, id: params[:id].to_i)
    end

    def create
      RateLimiter.new(current_user, "wiblio-review-create", 12, 1.hour).performed!
      data = params.require(:review_secret)
      raise ArgumentError unless data.is_a?(ActionController::Parameters)
      comment = data[:comment]
      raise ArgumentError unless comment.is_a?(String) && comment.strip.length.between?(1, 2000)
      raise ArgumentError unless data[:request_id].to_s.match?(/\A[0-9a-f-]{36}\z/)
      query(
        :create,
        comment: comment,
        request_id: data[:request_id],
        context: context(data),
        png: Screenshot.normalize(data[:png]),
      )
    rescue ArgumentError, TypeError
      head :unprocessable_entity
    end

    def update
      raise Discourse::InvalidAccess unless current_user.admin?
      data = params.require(:review_secret)
      raise ArgumentError unless data.is_a?(ActionController::Parameters)
      query(
        :update,
        id: params[:id].to_i,
        status: data[:status],
        revision: data[:revision],
        reason: data.fetch(:reason, ""),
      )
    rescue ArgumentError, TypeError
      head :unprocessable_entity
    end

    private

    def restrict_to_dev
      response.headers["Cache-Control"] = "private, no-store"
      unless Rails.env.test? || ENV["DISCOURSE_HOSTNAME"] == "dev.enstef.de"
        raise Discourse::NotFound
      end
    end

    def query(operation, data)
      result = Store.request(current_user, operation, data)
      if result["status"] == 200
        render json: result.fetch("result")
      else
        head result.fetch("status")
      end
    end

    def context(data)
      page = data[:page].to_s
      raise ArgumentError unless page.match?(/\A[a-zA-Z0-9._-]{1,120}\z/)
      dimensions =
        %i[width height screen_width screen_height].to_h do |name|
          value = Integer(data[name])
          raise ArgumentError unless (1..65_535).cover?(value)
          [name, value]
        end
      release = Rails.root.realpath.parent.basename.to_s
      dimensions.merge(
        page: page,
        theme: Integer(data[:theme]),
        version: release[/-(\h{12})\z/, 1],
        build: release,
      )
    end
  end
end
