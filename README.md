# statuskeel

[![CI](https://github.com/jkanie/statuskeel/actions/workflows/ci.yml/badge.svg)](https://github.com/jkanie/statuskeel/actions/workflows/ci.yml)

statuskeel is an open-source status page with uptime checks, built on Ruby on Rails 8.1. It checks your URLs on a schedule and opens an incident when a check fails a set number of times in a row. The public page shows the result and updates live in the browser with no page re-load.

![The public status page: 3 monitors with 90 days of uptime bars, and 1 resolved incident](docs/images/status-page.png)

The public page on the made-up sample data from `db/seeds.rb`, with 90 days of uptime history added.

It is for small teams and open-source projects that want a self-hosted status page on 1 server with no services beyond SQLite.

## Features

- Public status page at `/` with an overall state banner. Each monitor shows its state with 90 daily uptime bars and its uptime percentage.
- Live updates through Turbo Streams over Action Cable. The page has no JavaScript framework.
- Monitors with a URL (http or https), check interval, timeout, expected HTTP status range (default 200 to 399), optional body keyword, failure threshold (default 2), active flag.
- Checks run as Solid Queue jobs. Each check honours the timeout and follows at most 3 redirects. A check stores its result (up or down), HTTP status, response time, error text.
- Incidents open on their own when a monitor reaches its failure threshold and resolve on their own when it recovers, each time with an automatic update.
- Incidents by hand: statuses investigating, identified, monitoring, resolved. Impact none, minor, major, critical. Updates have rich text bodies (Action Text).
- A resolved incident on the public page shows how long it lasted, from its start to its resolution in whole days, hours, minutes ("lasted 2 hours 5 minutes").
- The admin list of monitors has a "Check all now" button that queues a check of every active monitor at once, such as after a deploy. Paused monitors are left out, and the button is not shown when every monitor is paused.
- The admin list of monitors counts the up, down, pending, paused ones at the top. Each count is a link that keeps only those monitors (`/admin/monitors?state=down`), such as to see at once which ones are down. Up, down, pending count only the active monitors, and a paused monitor counts as paused whatever its last state.
- The admin list of monitors finds a monitor by name or URL (`/admin/monitors?q=api`), in any case of A to Z, so `?q=Éclair` finds the name Éclair and `?q=éclair` does not. It works with a state, such as the down monitors whose URL holds a host name, and the count links keep the text.
- The admin page of a monitor lists its last 50 checks, and a link keeps only the failed ones (`/admin/monitors/ID?result=down`), such as to read the errors of a monitor that fails now and then.
- The admin list of incidents counts the unresolved and the resolved ones at the top. Each count is a link that keeps only those incidents.
- The Impact cell of each incident is a link that keeps only that impact (`/admin/incidents?impact=major`), such as to review the major incidents of a quarter. It works with the state and monitor filters.
- In that list, each monitor name is a link that keeps only that monitor's incidents (`/admin/incidents?monitor=ID`), with or without the unresolved or resolved filter.
- The admin list of incidents finds an incident by any part of its title (`/admin/incidents?q=checkout`), in any case of A to Z, as the monitor search does. It works with the state, monitor, impact filters, and their links keep the text.
- E-mail subscribers with double opt-in. Every e-mail has an unsubscribe link and supports RFC 8058 one-click unsubscribe. The admin list of subscribers finds an address by any part of it, in any case. Its 2 counts at the top are links that keep only the confirmed addresses or only the ones waiting for confirmation, with or without a search. "Down-load this list as CSV" gives the list as it is filtered on the screen (`/admin/subscribers.csv`), 1 row per address with `email_address`, `confirmed_at`, `subscribed_at` (UTC, ISO 8601), such as to move the confirmed addresses to another mail tool. An address that starts with `=`, `+`, `-`, `@` (such as `=1+2@example.com`, which the subscribe form takes) gets a `'` in front, as OWASP's CSV injection page advises, such that a spreadsheet does not read it as a formula.
- Incidents by e-mail (Action Mailbox): an admin's e-mail to `incidents@` opens an incident, a reply to `incident+<id>@` adds an update. A reply that starts with a line such as `status: resolved` also sets the status. Mail from other senders is bounced.
- `/status.json` for scripts and an SVG badge per monitor at `/badge/<id>.svg` for READMEs. The badge shows the 90-day uptime, or the last 30 or 7 days with `?days=30` or `?days=7` (any other value answers 400). Each monitor in the JSON carries its uptime over the last 90, 30, 7 days (`null` when those days hold no check). The JSON also lists the open incidents with their updates, plus the incidents resolved in the last 14 days (the 5 most recent, as on the page), each with `resolved_at` and `duration_seconds`. Caches may keep the JSON, the badges, the feed for 1 minute, while the HTML page stays private since it holds the subscribe form.
- An Atom feed of the newest 50 incident updates at `/incidents.atom`, for feed readers and for team messaging apps that post new feed entries. The public page links to it in its `<head>` and its footer. It sends an ETag. A reader that sends it back in `If-None-Match` gets 304 Not Modified, with no body, until an entry changes.
- Server-side request forgery guard: addresses in private, loopback, link-local, documentation, reserved ranges (from IANA's special-purpose registries, the same list as flagken's and eventken's) are refused at save time and again at check time (also after DNS changes and redirects), unless `ALLOW_PRIVATE_TARGETS` is on. An IPv6 address that carries an IPv4 address through a NAT64 gateway (`64:ff9b::/96`, as DNS64 gives in an IPv6-only network) or 6to4 (`2002::/16`) is judged by the IPv4 address inside it, so `64:ff9b::a00:5` counts as `10.0.0.5`.
- Admin sign-in with the Rails 8 authentication generator. There is no public sign-up.
- A `Content-Security-Policy` header on every response (`config/initializers/content_security_policy.rb`). Scripts run only from this app, and the inline importmap script carries a new nonce on each response. Any other inline script is refused, such as 1 that a bug in the HTML clean-up of an incident update would let through. No site can frame the pages, this 1 included (`frame-ancestors 'none'`), and forms post only back to this app. Styles keep `'unsafe-inline'`, because Trix and the Turbo progress bar add `<style>` elements while the page runs.
- Deploys to 1 server with Kamal 2. Secrets come from the environment, never from the repo.

## Rails parts in use

| Part | Where | What it does here |
| --- | --- | --- |
| Authentication generator | `app/controllers/concerns/authentication.rb`, `app/models/session.rb` | Admin sign-in with password reset by e-mail. The admin screens need a session. |
| `rate_limit` | `SessionsController`, `SubscribersController` | Limits sign-in attempts to 10 in 3 minutes and subscriptions to 5 in 10 minutes per IP address. |
| `params.expect` | Admin controllers | Strong parameters in the Rails 8 form. |
| Solid Queue | `app/jobs`, `config/recurring.yml` | Runs the checks and the subscriber e-mails. 2 recurring tasks enqueue due checks every minute and prune old data every day. |
| `limits_concurrency` | `CheckMonitorJob` | At most 1 check per monitor runs at a time. A 2nd one is discarded. |
| `ActiveJob.perform_all_later`, `ActionMailer.deliver_all_later` | `EnqueueDueChecksJob`, `NotifySubscribersJob` | Enqueue many jobs with 1 insert. |
| Solid Cable | `config/cable.yml` | Carries Turbo Stream broadcasts from job processes to browsers, in development too. |
| Solid Cache | `config/environments/production.rb` | The production cache, which also holds the rate limit counters. |
| Turbo Streams | `app/models/status_page.rb`, `app/views/status` | After each change, every open page gets new HTML for the parts that changed (banner, monitor row, incident lists). |
| Action Text | `IncidentUpdate#body` | Rich text incident updates in the admin screens, rendered on the page and in e-mails. |
| Action Mailbox | `app/mailboxes` | Opens and updates incidents from e-mail through the relay ingress. |
| Action Mailer | `app/mailers` | Confirmation e-mails, incident e-mails with `List-Unsubscribe` headers, bounce replies. Previews live in `test/mailers/previews`. |
| `generates_token_for` | `Subscriber` | Signed confirmation tokens that expire after 3 days and stop working once used, plus unsubscribe tokens. |
| `normalizes`, `enum` with `validate: true` | Models | Clean e-mail addresses and URLs, readable string enums that fail validation instead of raising. |
| `upsert` with `on_duplicate` | `DailyUptime.record!` | Adds each check to the per-day counts in 1 statement. |
| Jbuilder | `app/views/status/show.json.jbuilder` | The `/status.json` summary. |
| Builder, `atom_feed` | `app/views/incident_feeds/show.atom.builder` | The `/incidents.atom` feed. |
| Propshaft, import maps | `app/assets`, `config/importmap.rb` | CSS and JavaScript without Node or a build step. |
| Kamal 2, Thruster | `config/deploy.yml`, `.kamal/secrets`, `Dockerfile` | Container deploy to 1 server with automatic TLS. |
| Minitest, Capybara | `test/` | Tests for models, jobs, mailers, the mailbox, the cable connection, controllers, integration flows, the browser (system tests). |

The monitor model is called `UptimeMonitor` because Ruby already defines a `Monitor` class.

## Built with

| Part | Version |
| --- | --- |
| Ruby | 4.0.10 |
| Rails | 8.1.4.1 |
| Bundler | 4.0.20 |
| sqlite3 gem | 2.12.0 |
| Solid Queue | 1.7.2 |
| Solid Cache | 1.0.10 |
| Solid Cable | 4.1.0 |
| turbo-rails | 2.0.23 |
| stimulus-rails | 1.3.4 |
| importmap-rails | 2.2.3 |
| Propshaft | 1.3.2 |
| Puma | 8.2.1 |
| Kamal | 2.13.0 |
| Thruster | 0.1.30 |
| Capybara | 3.40.0 |
| Cuprite (Ferrum) | 1.0 (1.0.0) |
| WebMock | 6.0.0 |
| Minitest | 6.1.0 |
| Brakeman | 8.1.1 |
| RuboCop Rails Omakase | 1.1.0 |
| bundler-audit | 0.9.3 |

## Set-up

You need Ruby 4.0.10 (see `.ruby-version`). The sqlite3 gem brings its own SQLite library. The system tests also need Chrome or Chromium.

```sh
git clone https://github.com/jkanie/statuskeel.git
cd statuskeel
bin/setup --skip-server
```

`bin/setup` installs the gems and creates the development databases. Creating them also loads `db/seeds.rb`, which adds 3 sample monitors (example.com, example.org, example.net) and 1 resolved incident.

Create the admin. There is no sign-up page, so this is the only way in. The password needs at least 12 characters. Run the same command again to reset the password.

```sh
ADMIN_EMAIL=you@example.com ADMIN_PASSWORD='at least 12 characters' bin/rails admin:create
```

Start the app:

```sh
bin/dev
```

Open http://localhost:3000 for the status page and http://localhost:3000/session/new to sign in.

### Background jobs

`bin/dev` sets `SOLID_QUEUE_IN_PUMA=1`, so Puma starts the Solid Queue supervisor next to the web server. Its scheduler runs `EnqueueDueChecksJob` every minute and `PruneChecksJob` every day at 3:15 (`config/recurring.yml`). The first checks run within a minute of the start.

To run the jobs in their own process instead, start `bin/rails server` in 1 terminal and `bin/jobs` in another.

## Settings

Every setting is an environment variable. Production reads secrets only from the environment: the repo has no `config/master.key` and no `config/credentials.yml.enc`.

| Variable | Default | Used for |
| --- | --- | --- |
| `SECRET_KEY_BASE` | none, required in production | Signs cookies and the subscriber tokens. Create 1 with `bin/rails secret`. Development and tests use `tmp/local_secret.txt`. |
| `APP_HOST` | `status.example.com` | Production host name for links in e-mails and for the host check. |
| `STATUS_PAGE_TITLE` | `Statuskeel` | Title of the public page and of the e-mails. |
| `MAIL_FROM` | `Statuskeel <status@example.com>` | Sender of every e-mail. |
| `SMTP_ADDRESS` | not set | SMTP server for production e-mail. Without it, production sends through SMTP on localhost port 25 (the Rails default). |
| `SMTP_PORT` | `587` | SMTP port. |
| `SMTP_USERNAME` | not set | SMTP user name. |
| `SMTP_PASSWORD` | not set | SMTP password. |
| `RAILS_INBOUND_EMAIL_PASSWORD` | not set | Password of the Action Mailbox relay ingress. Requests to the ingress fail while it is not set. |
| `ALLOW_PRIVATE_TARGETS` | `false` | Any of `true`, `1`, `yes`, `on` lets monitors point at addresses in private, loopback, link-local, reserved ranges. Leave it off on a public server. |
| `CHECK_RETENTION_DAYS` | `90` | Days of checks and daily counts to keep. |
| `SOLID_QUEUE_IN_PUMA` | set by `bin/dev` and `config/deploy.yml` | Runs the Solid Queue supervisor inside Puma. |
| `JOB_CONCURRENCY` | `1` | Solid Queue worker processes (`config/queue.yml`). |
| `RAILS_MAX_THREADS` | `3` for Puma, `5` for the database pool | Puma threads and database connections. |
| `PORT` | `3000` | Puma port. |
| `RAILS_LOG_LEVEL` | `info` | Production log level. |
| `ADMIN_EMAIL`, `ADMIN_PASSWORD` | not set | Read only by `bin/rails admin:create`. |
| `BROWSER_PATH` | Chrome on the `PATH` | Chrome or Chromium binary for the system tests. |

## Deploy with Kamal

`config/deploy.yml` deploys to 1 server. The 4 SQLite databases and the Active Storage files live in the `statuskeel_storage` volume, so back up that volume.

1. Replace every value marked `CHANGE ME` in `config/deploy.yml`: `image`, the server address under `servers`, `proxy.host`, the `registry` server and user name, `APP_HOST`, `STATUS_PAGE_TITLE`, `MAIL_FROM`, `SMTP_ADDRESS`.
2. Point the DNS record of `proxy.host` at the server. Kamal Proxy gets a Let's Encrypt certificate for it.
3. Export the secrets that `.kamal/secrets` reads, on the machine you deploy from:

   ```sh
   export KAMAL_REGISTRY_PASSWORD=...          # registry access token
   export SECRET_KEY_BASE=$(bin/rails secret)
   export RAILS_INBOUND_EMAIL_PASSWORD=...     # shared with your mail server
   export SMTP_USERNAME=... SMTP_PASSWORD=...
   ```

4. Set up the server and deploy: `bin/kamal setup` the 1st time, `bin/kamal deploy` after that.
5. Create the admin in the running container:

   ```sh
   bin/kamal app exec --reuse -e ADMIN_EMAIL:you@example.com -e ADMIN_PASSWORD:'at least 12 characters' "bin/rails admin:create"
   ```

`bin/kamal config` parses this file with the placeholders in place. A deploy to a real server has not been run for this release.

The container starts with `bin/rails db:prepare`. It skips the sample data in production.

## Inbound e-mail

Action Mailbox uses the relay ingress in production (`config.action_mailbox.ingress = :relay`). Your mail server posts each raw message to `https://<APP_HOST>/rails/action_mailbox/relay/inbound_emails` with HTTP basic authentication: user name `actionmailbox`, password `RAILS_INBOUND_EMAIL_PASSWORD`.

From a host with the app checked out, Rails has a task per mail server:

```sh
bin/rails action_mailbox:ingress:postfix URL=https://status.example.com/rails/action_mailbox/relay/inbound_emails INGRESS_PASSWORD=...
```

The same request with curl, for a mail server that cannot run Ruby:

```sh
curl --fail -u "actionmailbox:$RAILS_INBOUND_EMAIL_PASSWORD" -H "Content-Type: message/rfc822" \
  --data-binary @message.eml https://status.example.com/rails/action_mailbox/relay/inbound_emails
```

Both forms were run against the app in production mode. An e-mail to `incidents@` opened an incident. A reply to `incident+<id>@` added an update without the quoted text.

| Address | Result |
| --- | --- |
| `incidents@<your domain>` | Opens an incident. The subject is the title, the body is the 1st update. |
| `incident+<id>@<your domain>` | Adds an update to incident `<id>`. If the 1st line reads `status: <status>` (`investigating`, `identified`, `monitoring`, `resolved`, in any case), the incident takes that status and the line is left out of the update. Without that line the status stays as it is. Any other status bounces with a reply that lists the 4 valid ones. |

Only mail whose `From` address belongs to an admin is accepted. Everything else is bounced with a short reply. The check trusts the `From` header, so let your mail server check SPF, DKIM, DMARC before it relays a message.

In development, the Action Mailbox conductor at http://localhost:3000/rails/conductor/action_mailbox/inbound_emails lets you send a test e-mail through the same mailbox.

## Tests

```sh
bin/rails test           # 162 runs, 892 assertions, 0 failures
bin/rails test:system    # 4 runs, 33 assertions, 0 failures
bin/rubocop              # 108 files inspected, no offenses detected
bin/brakeman --no-pager  # 0 security warnings
bin/importmap audit      # No vulnerable packages found
bin/bundler-audit        # No vulnerabilities found
bin/ci                   # runs all of the above plus the seeds
```

The counts are from a run on Linux with Ruby 4.0.10. Outbound HTTP is stubbed with WebMock and DNS answers are made up in `test/test_helper.rb`, so the tests do not reach the network.

The system tests drive headless Chrome with Cuprite over the DevTools protocol, so no chromedriver is needed. They use the Chrome on the `PATH`, or the binary in `BROWSER_PATH`. 1 of them opens the public page and fails a monitor twice, then lets the monitor recover. After each step it checks the banner, the monitor row, the incident lists. At the end it checks that the page did not re-load. Another 1 signs in, moves through the admin pages, opens an incident with the Trix editor, and fails on the 1st `securitypolicyviolation` event that Chrome fires, such that a change that needs a wider policy shows up as a failed test instead of a broken page.

GitHub Actions (`.github/workflows/ci.yml`) runs the same checks in 5 jobs: `scan_ruby`, `scan_js`, `lint`, `test`, `system-test`. A 6th job, `readme`, follows [Set-up](#set-up) as written (in the checked-out commit, so without the clone), creates the admin, starts `bin/dev`, then checks that the status page lists the 3 sample monitors, that the admin signs in, that the first checks run within a minute. `scripts/readme_check.py` reads the steps from this file, such that a README step that stops working fails CI. The jobs get a token that can only read the repository (`permissions: contents: read`), because no job writes to it.

Besides pushes and pull requests, GitHub Actions runs the CI work-flow every Monday at 10:13 UTC. A break that comes from a new release of a tool, a package, the runner image then shows within a week, with no push needed.

## Licence

MIT. See [LICENSE](LICENSE).
