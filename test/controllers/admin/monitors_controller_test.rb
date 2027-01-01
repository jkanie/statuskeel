require "test_helper"

class Admin::MonitorsControllerTest < ActionDispatch::IntegrationTest
  setup { sign_in_as users(:one) }

  test "index and show" do
    get admin_monitors_path
    assert_response :success
    assert_select "td", text: "https://api.example.com/health"

    monitor = uptime_monitors(:website)
    monitor.record_check!(up_result)
    get admin_monitor_path(monitor)
    assert_response :success
    assert_select "table tbody tr", 1
  end

  test "show keeps only the failed checks with result=down" do
    monitor = uptime_monitors(:website)
    get admin_monitor_path(monitor)
    assert_select "p", text: "No checks yet."
    get admin_monitor_path(monitor, result: "down")
    assert_select "h2", text: "Last 50 failed checks"
    assert_select "p", text: "No failed checks."

    monitor.record_check!(up_result)
    monitor.record_check!(down_result)
    monitor.record_check!(up_result)
    get admin_monitor_path(monitor)
    assert_select "h2", text: "Last 50 checks"
    assert_select "table tbody tr", 3
    assert_select "a[href=?]", admin_monitor_path(monitor, result: "down"), text: "Show only the failed checks"

    get admin_monitor_path(monitor, result: "down")
    assert_select "table tbody tr", 1
    assert_select "table tbody tr td span.state-down", text: "down"
    assert_select "a[href=?]", admin_monitor_path(monitor), text: "Show every check"
    # Any other value lists every check.
    get admin_monitor_path(monitor, result: "up")
    assert_select "table tbody tr", 3
  end

  test "index counts each state and keeps only 1 of them" do
    uptime_monitors(:api).update!(status: :down)
    get admin_monitors_path
    assert_select "p.muted a", text: "1 up"
    assert_select "p.muted a[href=?]", admin_monitors_path(state: "down"), text: "1 down"
    assert_select "p.muted a", text: "0 pending"
    assert_select "p.muted a", text: "1 paused"
    assert_select "table tbody tr", 3

    get admin_monitors_path(state: "down")
    assert_select "table tbody tr", 1
    assert_select "td a", text: "API"
    assert_select "p.muted", text: /Showing only the down ones/
    assert_select "a[href=?]", admin_monitors_path, text: "Show all"

    # A paused monitor counts as paused whatever its last state, and is not counted as up or down.
    get admin_monitors_path(state: "paused")
    assert_select "table tbody tr", 1
    assert_select "td a", text: "Old site"

    get admin_monitors_path(state: "pending")
    assert_select "table", 0
    assert_select "p.muted", text: "No pending monitors."

    get admin_monitors_path(state: "sideways")
    assert_select "table tbody tr", 3
    assert_select "a", text: "Show all", count: 0
  end

  test "index finds monitors by name or URL, with a state too" do
    get admin_monitors_path(q: "api")
    assert_select "table tbody tr", 1
    assert_select "td a", text: "API"
    assert_select "input[name=q][value=?]", "api"
    assert_select "a[href=?]", admin_monitors_path, text: "Show all"

    # The URL counts too, in any case, and a count link keeps the text.
    get admin_monitors_path(q: uptime_monitors(:paused).url.upcase)
    assert_select "td a", text: "Old site"
    assert_select "p.muted a[href=?]", admin_monitors_path(state: "up", q: uptime_monitors(:paused).url.upcase)

    # % and _ are taken as written, not as patterns.
    get admin_monitors_path(q: "%")
    assert_select "table", 0
    assert_select "p.muted", text: "No monitor's name or URL holds \"%\"."

    get admin_monitors_path(q: "api", state: "paused")
    assert_select "table", 0
    assert_select "input[type=hidden][name=state][value=paused]"
    assert_select "p.muted", text: "No paused monitor's name or URL holds \"api\"."
  end

  test "index finds a monitor by its own name when the name has letters past A to Z" do
    UptimeMonitor.create!(name: "Éclair API", url: "https://example.com/eclair", interval_seconds: 60)

    # Ruby's downcase made the text éclair, while SQLite's LOWER() kept the name's É, so the name's own text found
    # nothing. Only A to Z are folded now, on both sides.
    get admin_monitors_path(q: "Éclair")
    assert_select "td a", text: "Éclair API"
    get admin_monitors_path(q: "ÉCLAIR api")
    assert_select "td a", text: "Éclair API"
    get admin_monitors_path(q: "éclair")
    assert_select "table", 0
  end

  test "index has no counts when there is no monitor" do
    UptimeMonitor.destroy_all
    get admin_monitors_path
    assert_select "p.muted", text: "No monitors yet."
    assert_select "p.muted a", 0
  end

  test "create" do
    assert_difference -> { UptimeMonitor.count } => 1 do
      post admin_monitors_path, params: { uptime_monitor: { name: "Shop", url: "https://shop.example.com", interval_seconds: 120,
                                                            timeout_seconds: 5, expected_status_min: 200, expected_status_max: 299,
                                                            keyword: "Add to cart", failure_threshold: 3, active: "1" } }
    end

    monitor = UptimeMonitor.find_by!(name: "Shop")
    assert_redirected_to admin_monitor_path(monitor)
    assert_equal [ 120, 5, 200..299, "Add to cart", 3 ],
                 [ monitor.interval_seconds, monitor.timeout_seconds, monitor.expected_statuses, monitor.keyword, monitor.failure_threshold ]
  end

  test "create refuses a NUL character and a blank active" do
    fields = { name: "Shop", url: "https://shop.example.com", interval_seconds: 120, timeout_seconds: 5,
               expected_status_min: 200, expected_status_max: 299, keyword: "", failure_threshold: 3, active: "1" }
    # Each of these gave 500 before.
    [ { name: "Sh\0op" }, { keyword: "Add\0" }, { active: "" } ].each do |change|
      assert_no_difference -> { UptimeMonitor.count } do
        post admin_monitors_path, params: { uptime_monitor: fields.merge(change) }
      end
      assert_response :unprocessable_entity
    end
    assert_select "li", "Active must be on or off"
  end

  test "create refuses a private target (SSRF)" do
    assert_no_difference -> { UptimeMonitor.count } do
      post admin_monitors_path, params: { uptime_monitor: { name: "Metadata", url: "http://169.254.169.254/latest/meta-data/" } }
    end
    assert_response :unprocessable_entity
    assert_select ".flash-alert li", /is refused: 169\.254\.169\.254 resolves to 169\.254\.169\.254, a private or reserved address/
  end

  test "create accepts a private target when ALLOW_PRIVATE_TARGETS is on" do
    with_private_targets_allowed do
      post admin_monitors_path, params: { uptime_monitor: { name: "Router", url: "http://192.168.1.1/" } }
    end
    assert UptimeMonitor.exists?(name: "Router")
  end

  test "update and destroy" do
    monitor = uptime_monitors(:api)
    patch admin_monitor_path(monitor), params: { uptime_monitor: { name: "Public API", active: "0" } }
    assert_redirected_to admin_monitor_path(monitor)
    assert_equal "Public API", monitor.reload.name
    assert_not monitor.active?

    monitor.record_check!(up_result)
    assert_difference -> { UptimeMonitor.count } => -1, -> { Check.count } => -1 do
      delete admin_monitor_path(monitor)
    end
    assert_redirected_to admin_monitors_path
  end

  test "check now enqueues a check" do
    monitor = uptime_monitors(:website)
    assert_enqueued_with job: CheckMonitorJob, args: [ monitor ] do
      post check_admin_monitor_path(monitor)
    end
    assert_redirected_to admin_monitor_path(monitor)
  end

  test "check all now enqueues a check of every active monitor" do
    active = UptimeMonitor.active.ordered.to_a
    assert active.any?
    assert UptimeMonitor.where(active: false).exists?

    get admin_monitors_path
    assert_select "form[action=?] button", check_all_admin_monitors_path, text: "Check all now"

    assert_enqueued_jobs active.size, only: CheckMonitorJob do
      post check_all_admin_monitors_path
    end
    active.each { |monitor| assert_enqueued_with job: CheckMonitorJob, args: [ monitor ] }
    assert_redirected_to admin_monitors_path
    assert_equal "#{active.size} #{active.size == 1 ? "check" : "checks"} queued.", flash[:notice]
  end

  test "check all now is not offered when every monitor is paused" do
    UptimeMonitor.update_all(active: false)
    get admin_monitors_path
    assert_select "form[action=?]", check_all_admin_monitors_path, 0
    assert_no_enqueued_jobs only: CheckMonitorJob do
      post check_all_admin_monitors_path
    end
    assert_equal "0 checks queued.", flash[:notice]
  end
end
