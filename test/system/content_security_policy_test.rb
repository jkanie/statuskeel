require "application_system_test_case"

# Every page runs under the Content-Security-Policy header from
# config/initializers/content_security_policy.rb. Chrome fires a
# securitypolicyviolation event for each thing that the policy refuses, and
# this test fails on the 1st one, such that a change that needs a wider
# policy shows up here instead of as a broken page.
class ContentSecurityPolicyTest < ApplicationSystemTestCase
  setup do
    # Added through DevTools, so it runs in every new document before the
    # page's own scripts, and the policy does not apply to it.
    page.driver.browser.page.command(
      "Page.addScriptToEvaluateOnNewDocument",
      source: <<~JS
        window.cspViolations = [];
        document.addEventListener("securitypolicyviolation", (e) => {
          window.cspViolations.push(e.violatedDirective + " " + (e.blockedURI || "inline"));
        });
      JS
    )
  end

  test "the public page, sign-in and the admin pages run with no violation" do
    visit root_path
    assert_selector "#overall"
    assert_no_violations

    visit new_session_path
    fill_in "E-mail address", with: users(:one).email_address
    fill_in "Password", with: "password"
    click_on "Sign in"
    assert_current_path admin_monitors_path
    assert_no_violations

    # Turbo Drive follows these links inside 1 document.
    page.execute_script("window.sameDocument = true")
    click_on "Incidents"
    assert_current_path admin_incidents_path
    click_on "Subscribers"
    assert_current_path admin_subscribers_path
    click_on "Monitors"
    assert_current_path admin_monitors_path
    assert page.evaluate_script("window.sameDocument"), "Turbo must not reload the page"
    assert_no_violations

    visit new_admin_incident_path
    fill_in "Title", with: "Slow logins"
    find("trix-editor").click
    find("trix-editor").send_keys("Logins take 10 seconds.")
    find("trix-editor").send_keys([ :control, "b" ], " Looking into it.")
    click_on "Open incident"
    assert_text "Slow logins"
    assert_text "Logins take 10 seconds."
    assert_no_violations

    visit root_path
    assert_selector "#incidents", text: "Slow logins"
    assert_no_violations
  end

  test "the header refuses inline scripts and framing" do
    visit root_path
    policy = page.driver.response_headers["content-security-policy"]
    assert_match(/script-src 'self' 'nonce-[A-Za-z0-9+\/]+=*'/, policy)
    assert_includes policy, "frame-ancestors 'none'"
    assert_includes policy, "object-src 'none'"

    page.execute_script(<<~JS)
      const s = document.createElement("script");
      s.textContent = "window.injected = true";
      document.body.append(s);
    JS
    assert_nil page.evaluate_script("window.injected")
    assert_equal [ "script-src-elem inline" ], page.evaluate_script("window.cspViolations")
  end

  private
    def assert_no_violations
      assert_equal [], page.evaluate_script("window.cspViolations"), "CSP violations on #{page.current_path}"
    end
end
