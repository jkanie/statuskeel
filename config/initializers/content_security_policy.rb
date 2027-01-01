# Be sure to restart your server when you modify this file.

# The Content-Security-Policy header. Scripts run only from this app: the
# importmap script that javascript_importmap_tags writes inline carries a
# fresh nonce per response, and any other inline script, or a script from
# another site, is refused. No site can frame the pages, this 1 included, and
# forms post only back to this app.
# See https://guides.rubyonrails.org/security.html#content-security-policy-header
#
# Styles keep 'unsafe-inline', because Trix and the Turbo progress bar add
# <style> elements at run time.
Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src :self
    policy.base_uri :self
    policy.connect_src :self
    policy.font_src :self, :data
    policy.form_action :self
    policy.frame_ancestors :none
    policy.img_src :self, :data, :blob
    policy.object_src :none
    policy.script_src :self
    policy.style_src :self, :unsafe_inline
  end

  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[script-src]
end
