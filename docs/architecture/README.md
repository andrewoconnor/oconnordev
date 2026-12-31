# Architecture

![oconnordev AWS architecture](overview.svg)

`overview.svg` is generated. To change it, edit
`scripts/docs/generate_architecture_diagram.py` and run
`python3 scripts/docs/generate_architecture_diagram.py`. Commit both files.

## Threat model

These principals have less trust than the owner:

- A process that can write to the adapter's stdin.
- Authors of remote MCP tool descriptions and provider content, such as mail,
  calendar events and GitHub data.
- An anonymous browser that calls the OAuth callback URL.
- A contributor who controls pull request code, workflow inputs or build files.
- Public visitors to the static sites.

The protected assets are Cognito and OAuth tokens, provider passwords and API
keys, private mail and financial records, cloud read access, GitHub write
access, the site deploy roles, the integrity of released site bytes and tool
images, owner approval of tool calls, and the HMAC secret that signs alarm
messages to Hermes.

### Adapter

`hermes_agentcore_adapter.py` reads newline-delimited JSON-RPC from stdin. It
forwards only `initialize`, `notifications/initialized`, `tools/list`,
`tools/call` and `ping`. A `tools/call` name must belong to exactly one target
in the adapter manifests. The adapter rejects a tool name that two targets
claim. It limits a stdin line to 1 MiB and a gateway response to 2 MiB. It sends
requests only over HTTPS on port 443, to `mcp.oconnor.dev` or an AgentCore
gateway host at `/mcp` and to a Cognito domain at `/oauth2/token`.

### Provider content

Tool descriptions and provider responses reach the model as untrusted input.
After a session reads mail or calendar data, the
[mail guard](../runbooks/hermes-mail-guard.md) requires owner approval for every
tool that is not a read tool.

### OAuth callback

`oauth-callback.tf` exposes the callback Lambda through a Function URL with no
authentication and a reserved concurrency of 1. The Schwab Lambda signs each
AgentCore session URI and a 10-minute expiry with an HMAC key from SSM
Parameter Store and sends a `/start` link. `/start` sets a cookie with that signed value and redirects to
AgentCore. `/callback` requires an unexpired cookie and the password of the
Cognito user `owner` before it calls `CompleteResourceTokenAuth` with the fixed
user ID `owner`. See the [Schwab runbook](../runbooks/schwab-mcp.md).

### Static sites

Each site bucket blocks public access. Its bucket policy allows CloudFront to
read objects only when `AWS:SourceArn` matches the site's distribution.
CloudFront redirects HTTP to HTTPS and sets HSTS, CSP and Permissions-Policy.
See [static-site headers](../static-site-security-headers.md) and
[GitHub Actions site deployment](#github-actions-site-deployment).

## Account and stack boundaries

The account map in `infra/aws/accounts.json` is the sole repository source for cross-account IDs and the Organizations ID. A stack uses `aws_caller_identity.current.account_id` for its own account; provider assume-role configuration reads its own ID from the same file because provider blocks cannot refer to OpenTofu data sources. Account IDs are deterministic, so they are not passed as Spacelift stack outputs. Only generated resources create cross-stack output references.

`general` owns Organizations, the service control policy, IAM Identity Center, the organization CloudTrail trail, the cost and usage export, and delegation of Config, CloudTrail and Access Analyzer administration to `security`. `security` owns centralized audit storage, the organization Access Analyzer, the CloudWatch logs sink, Athena cost analytics and the security-account AgentCore gateway. `tools` owns the shared Cognito-protected gateway and its GitHub, AWS, Spacelift, Outlook, Thundermail, Google, Schwab and Plaid targets; OpenTofu resource and service labels remain Hermes-specific. `production` owns the public MCP endpoint, the shared oconnor.dev zone, the wildcard certificate and the DNSSEC signing key; `oconnordev-resume` owns the resume site (`infra/aws/oconnordev`); `drumrollworld` owns its static site, the drumroll.world zone and that zone's certificate. Both zones sign with production's DNSSEC key. The `oconnordev-resume` and `drumrollworld` stacks deploy into the PRODUCTION account.

## Tools-account Lambdas

Lambda sources live under `infra/aws/tools/lambdas/`: `spacelift_session_token/`,
`thundermail_mcp/`, `schwab/`, `plaid/`, `oauth_callback/` and `alarm_webhook/`. The tools project root covers them,
so no extra Spacelift project glob is needed.

`ecr.tf` defines the shared `oconnordev-tools` image repository, its Lambda pull
policy and the image publisher role. On master, `tool-image.yml` builds and tests
the Thundermail image and publishes it to that repository. It does not deploy.
`local.thundermail_image_digest` pins the deployed digest. To deploy a new image,
change the local and apply the tools stack.

### Thundermail

`thundermail-runtime.tf` and `target-thundermail.tf` define an arm64 Rust Lambda
that reads Thundermail mail over IMAP and the default calendar over CalDAV. The
gateway invokes it directly as a native Lambda target (`mcp.lambda`), with inline
schemas and one Cedar read permit for each tool. There is no Function URL, HTTP
server or Lambda Web Adapter. The runtime reads the app password from an owner-managed SSM
`SecureString` parameter. The adapter exposes
`thundermail-` names and forwards them as `thundermail___` actions. See
[the runbook](../runbooks/thundermail-mcp.md).

### Outlook

`target-outlook.tf` defines an `outlook` OpenAPI target for five read-only
Microsoft Graph mail and calendar operations. The gateway uses user-delegated
OAuth through AgentCore Identity, which authenticates to Microsoft with a
KMS-signed client assertion instead of a client secret. See
[the runbook](../runbooks/outlook-mcp.md).

### Schwab

`target-schwab.tf` defines a `schwab` Lambda target for seven read-only Schwab
account and market data operations, with no order endpoints. The Lambda in
`schwab-runtime.tf` gets the owner's Schwab token from AgentCore Identity under a
fixed user ID. Schwab consent expires after seven days. The Lambda then returns
a consent link to Hermes, and the hosted callback in `oauth-callback.tf`
completes the consent.
See [the runbook](../runbooks/schwab-mcp.md).

### Plaid

`plaid-runtime.tf` and `target-plaid.tf` define an ARM Python ZIP Lambda with
local Item discovery and six fixed production read POSTs. Only its dedicated
role reads the owner-managed Secrets Manager container; the Gateway can invoke
only the exact function. There are no model-exposed consent or mutation tools.
See [the runbook](../runbooks/plaid-mcp.md), including the shared payload-logging
privacy prerequisite and target-before-adapter activation order.

### Google

`target-google.tf` defines a `google` OpenAPI target for five read-only Gmail and
Google Calendar operations. The gateway uses user-delegated Google OAuth through
AgentCore Identity, which stores and refreshes the token. No Lambda runs for
Google. See [the runbook](../runbooks/google-mcp.md).

## Google Auth ownership

The administrative `oconnordev` stack owns the protected, autodeploy-disabled
native GCP stack/integration outside the AWS stack loop. `infra/gcp/google-auth`
contains project `adept-presence-510022-p7` (`693193037198`, `oconnordev-tools`),
manual WIF pool/provider, bootstrap service account, and additive Browser/read
memberships. Native Spacelift authentication is separate from the incomplete
manual WIF configuration. All managed objects have `prevent_destroy`; project,
pool/provider and service account use ABANDON. Billing, APIs, authoritative IAM,
impersonation and Gmail OAuth remain outside this root's scope.

Configuration and offline tests do not prove live reconciliation. Use the
[Google Auth runbook](../runbooks/gcp-google-auth-discovery.md) for exact identity,
provider preservation and owner plan gates.

## Audit architecture

`general` owns the organization CloudTrail trail. `security` owns the CloudTrail and AWS Config destination buckets, their explicit S3 bucket policies, the Config organization aggregator, and the security-account gateway. The Config recorders in all four accounts deliver to the central Config bucket. The trail and bucket policy intentionally avoid a reverse stack dependency: the trail uses the bucket name as configuration, while the bucket policy constructs the trail ARN from the account map.

The bucket policies remain explicit policy documents attached directly to `aws_s3_bucket_policy` resources. Keep their principals, account conditions, and service conditions directly reviewable.

## Monitoring and cost data

TOOLS and PRODUCTION link their CloudWatch log groups to the `oconnordev-security-logs` OAM sink in `security`. See [cross-account CloudWatch log queries](../aws-cloudwatch-log-sharing.md).

`general` exports organization cost and usage data to the `oconnordev-org-cost-usage` bucket. `security` queries that data through the `hermes-analytics` Athena workgroup, which the security gateway role can use. See [cost analytics](../aws-cost-analytics.md).

## Alerts

TOOLS and PRODUCTION each have an `oconnordev-alerts` SNS topic with an email subscription to `andrew@oconnor.dev`. Email delivery starts after the owner confirms the subscription email that AWS sends. The topics are unencrypted: CloudWatch alarms can publish to an encrypted topic only through a customer-managed KMS key, and alerts hold only alarm names and metric values.

The TOOLS topic receives the gateway user-error and Spacelift session-token alarms. In PRODUCTION, `infra/modules/static-site` creates a Route 53 health check for each site. It requests `https://<domain>/` every 30 seconds from us-east-1, us-west-1 and us-west-2 and requires the site's configured text in the first 5,120 bytes. Checkers outside the US would receive 403 from the distributions' geo allowlist. Each site's alarm notifies the PRODUCTION topic after five minutes unhealthy and again when the site recovers. The `general` budget emails the owner directly.

CloudWatch alarm state changes also reach Hermes. An EventBridge rule in PRODUCTION forwards `ALARM` and `OK` state changes to the TOOLS default event bus, whose bus policy admits only the PRODUCTION account. A TOOLS rule sends those events and TOOLS's own alarm state changes to the `hermes-alarm-webhook` Lambda. The owner creates and rotates the SSM SecureString `/hermes/webhooks/aws-alarms-hmac` in TOOLS using the route's HMAC secret; a new secret must also be set on the Hermes route. The Lambda reads the secret and POSTs the alarm name, states, reason, account and region to the Hermes Cloud `aws-alarms` route. It signs each request with the route's generic scheme: HMAC-SHA256 of `<timestamp>.<body>` in `X-Webhook-Signature-V2`, with `X-Webhook-Timestamp` and the event ID as `X-Request-ID`. The route is deliver-only with no toolsets, so Hermes forwards the rendered text to Telegram without an agent run. Email remains the fallback when a webhook delivery fails.

## AgentCore trust boundaries

`tools` owns one Cognito-protected AgentCore Gateway, one execution role, and the ENFORCE policy engine. Cognito client-credentials authentication establishes the machine caller; Cedar policies authorize target-prefixed action names. The owner manages both app clients in the `hermes-mcp-m2m` pool. `hermes-mcp-local-adapter` uses a generated secret, `client_credentials`, only `hermes-mcp/invoke` and 60-minute access tokens. `hermes-oauth-callback` uses `ALLOW_ADMIN_USER_PASSWORD_AUTH` with user existence errors suppressed. OpenTofu pins their nonsecret IDs in `gateway-auth.tf` and `oauth-callback.tf` and does not detect app client drift. The adapter caches the returned `expires_in` lifetime and refreshes with its existing 60-second skew, or once after a gateway 401; extending validity does not force periodic token requests when idle. Shared gateway and authentication resources are in `gateway.tf` and `gateway-auth.tf`; target-specific credentials, target definitions, and Cedar rules are in `target-github.tf`, `target-aws.tf`, `target-spacelift.tf`, `target-thundermail.tf`, `target-google.tf`, `target-outlook.tf`, `target-schwab.tf`, and `target-plaid.tf`. GitHub PAT and Spacelift credentials remain separate from gateway-wide IAM.

The security-account gateway is a separate AWS_IAM trust boundary. Its resource policy admits the Hermes gateway role; its execution role's explicit read-deny policy remains directly inspectable. It does not use the Hermes OAuth Cedar engine.

## GitHub Actions site deployment

Each static-site workflow authenticates with GitHub OIDC to its own
TOOLS environment-scoped broker (`oconnordev-production` or
`drumrollworld-production`), then assumes only its own site deploy role in
PRODUCTION. Each deploy role trusts its corresponding broker, not the other
site’s broker. `oconnordev-resume` (`infra/aws/oconnordev`) owns the resume
role/distribution outputs; DrumrollWorld owns its outputs. Both reach the
GitHub repository-configuration stack through their workload dependencies.

The check job checks out `github.sha`, runs locked builds, lint/format, app
tests and the actual-HCL CSP browser proof, then packages tested public bytes.
The deploy job checks out the same `github.sha` and downloads the same-run,
SHA-named artifact. It verifies the archive digest and validates app-scoped
freshness before AWS credentials: exact fetched master and tested commits
must agree on app, deploy scripts, shared build inputs, security proof and
site policy/module inputs. Infrastructure/docs-only successors may deploy
the preserved tested artifact; relevant input changes reject stale runs.
It never blindly checks out master or rebuilds untested bytes.

Each site has separate per-ref concurrency with active-run cancellation
disabled. Concurrency is not FIFO and may replace pending runs; neither it
nor freshness verification provides an atomic release switch. S3 publication
and CloudFront invalidation remain non-atomic. DrumrollWorld’s locked
esbuild release self-hosts Three.js, Globe.gl and KTX2 JS/WASM. Its CSP proof
uses checksum-pinned genuine upstream KTX2 fixtures and Playwright’s pinned
Chromium, not manually provisioned fixtures or production artwork.
See [DrumrollWorld deployment](../runbooks/drumrollworld-deployment.md).

## Stack dependency order

`general -> security -> tools -> production -> {oconnordev-resume, drumrollworld}`. `infra/spacelift/dependencies.tf` defines each edge and the outputs it passes:

- `security` consumes the cost export bucket name and data location from `general`. It also waits for management-account delegated-administrator setup.
- `tools` consumes the security gateway URL and ARN and the CloudWatch logs sink ARN from `security`.
- `production` consumes the gateway origin hostname from `tools` and the CloudWatch logs sink ARN from `security`.
- Both site workloads consume production's DNSSEC key ARN. Resume also consumes the shared zone ID and wildcard certificate ARN.
- When enabled, `oconnordev-github-repository-config` consumes the site deploy role ARNs and CloudFront distribution IDs from both sites, and the broker role ARNs from `tools`.

The zone/certificate remain in production for the Hermes endpoint. Site resources share the local `infra/modules/static-site` module. Those generated values retain explicit Spacelift dependency references; deterministic account IDs and role names stay file-based cross-account references. Audit destination buckets live in `security`, while the organization trail is owned in `general`; first creation and enablement follow [`docs/runbooks/infrastructure-bootstrap.md`](../runbooks/infrastructure-bootstrap.md).
