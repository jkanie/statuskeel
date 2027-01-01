class Admin::IncidentsController < Admin::BaseController
  before_action :set_incident, only: %i[show edit update destroy]

  # ?state=unresolved or ?state=resolved keeps 1 side of the counts at the top. Any other value lists every incident.
  STATES = %w[unresolved resolved].freeze

  # ?monitor=ID keeps the incidents of 1 monitor, with or without ?state. An id with no monitor lists every incident.
  def index
    @incidents = Incident.newest_first.includes(:uptime_monitor)
    @state = params[:state].to_s if STATES.include?(params[:state].to_s)
    @incidents = @incidents.public_send(@state) if @state
    @monitor = UptimeMonitor.find_by(id: params[:monitor]) if params[:monitor].present?
    @incidents = @incidents.where(uptime_monitor: @monitor) if @monitor
    # ?impact=major keeps 1 impact, with the other filters too. Any other value keeps every impact.
    @impact = params[:impact].to_s if Incident::IMPACTS.include?(params[:impact].to_s)
    @incidents = @incidents.where(impact: @impact) if @impact
    # ?q=checkout keeps the incidents whose title holds the text, in any case of A to Z, as the monitor search does.
    @query = params[:q].to_s.strip
    if @query.present?
      like = "%#{Incident.sanitize_sql_like(@query.downcase(:ascii), "!")}%"
      @incidents = @incidents.where("LOWER(title) LIKE ? ESCAPE '!'", like)
    end
  end

  def show
    @update = @incident.updates.new(status: @incident.status)
  end

  def new
    @incident = Incident.new(impact: :minor, status: :investigating)
  end

  def create
    @incident = Incident.new(incident_params)
    body = params.dig(:incident, :body)

    if body.blank?
      @incident.errors.add(:base, "The first update needs a message")
      render :new, status: :unprocessable_entity
    elsif @incident.valid?
      @incident = Incident.open!(**incident_params.to_h.symbolize_keys, body:)
      redirect_to admin_incident_path(@incident), notice: "Incident opened. Subscribers are being e-mailed."
    else
      render :new, status: :unprocessable_entity
    end
  end

  def edit
  end

  def update
    if @incident.update(incident_params.except(:status))
      redirect_to admin_incident_path(@incident), notice: "Incident updated."
    else
      render :edit, status: :unprocessable_entity
    end
  end

  def destroy
    @incident.destroy!
    redirect_to admin_incidents_path, notice: "Incident deleted.", status: :see_other
  end

  private
    def set_incident
      @incident = Incident.find(params[:id])
    end

    def incident_params
      params.expect(incident: %i[title impact status uptime_monitor_id])
    end
end
