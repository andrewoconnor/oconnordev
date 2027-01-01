# Infrastructure bootstrap and state safety

Use this runbook for new stack bootstraps and state-sensitive AWS changes. The current account boundaries and dependency graph are described in [the architecture overview](../architecture/README.md).

## Privileged runs

Keep pull requests set to **Collaborators only** under GitHub Settings → General → Features. The required validation workflow checks the repository setting on pull requests to `master`, not continuously. Keep Spacelift's default [fork exclusion](https://docs.spacelift.io/concepts/policy/push-policy#allow-forks); do not enable `allow_fork`.

All stacks ignore repository runtime configuration and disable run promotion and automatic applies. OpenTofu initialization requires `TRACKED` on `master` except for the branch previews below. The hook stops OpenTofu, not credential issuance. Review all code before merging.

The guard also rejects `TASK`, `TESTING`, `PARSE` and `DESTROY`, even on `master`. This does not prevent a tracked apply from deleting resources. For an intentional teardown, the owner must review and apply a temporary exception allowing `DESTROY` on `master` only for the target stack, then restore the guard if the stack remains. Stack deletion protection is separate.

### GENERAL, TOOLS and SECURITY credentials

GENERAL requires tracked `master` runs. Planning uses `spacelift-general-plan`. It can read organization accounts, the managed Identity Center user and group, budget subscribers, cost-export configuration and bucket object names. It cannot assume roles or download objects. The administrator trusts the dedicated write ID and the combined recovery ID. The combined integration is unattached.

Keep `TF_VAR_enable_general_apply` unset on `oconnordev` until a fresh tracked GENERAL run reports `Verified GENERAL plan identity` and no changes. Set it to `true` and apply the controller to attach the writer. Discard stale runs and verify `Verified GENERAL apply identity` on a fresh manually approved tracked run.

TOOLS uses direct credentials and checks the account and role before each phase. Only the plan integration can assume `spacelift-tools-plan`. Only the apply integration can assume the TOOLS `spacelift` role. Applies require manual approval on tracked `master`. The planner can read Lambda deployment packages and configuration, Cognito user attributes, IAM policies and AgentCore metadata. It has no grants for SSM, secret values, Cognito app client descriptions, direct KMS decryption, invocation or role assumption.

Keep `TF_VAR_enable_tools_apply=true` on `oconnordev` for writes. After credential changes, discard stale runs and verify `Verified TOOLS plan identity` and `Verified TOOLS apply identity` on a fresh tracked run.

SECURITY uses direct credentials and checks its account and phase role before planning and applying. Its administrator trusts only the exact native SECURITY apply ID. Keep independent recovery access. The reader can list audit bucket object names and read IAM policies, named query text and gateway metadata. Never grant it object reads, query execution or role chaining.

Keep `TF_VAR_enable_security_apply=true` on `oconnordev` for writes. After credential changes, discard stale runs and verify `Verified SECURITY plan identity` and `Verified SECURITY apply identity` on a fresh tracked run.

Before changing trust, confirm independent administrator access to GENERAL and TOOLS. Apply `oconnordev` first and compare `TF_VAR_general_trust` and `TF_VAR_spacelift_external_ids` on `oconnordev-general` with the native phase and recovery IDs. Review fresh tracked plans before approving trust updates. Verify new sessions after each change. If locked out, use independent administrator access to restore the verified native trust and reconcile the configuration.

### PRODUCTION phase credentials

PRODUCTION uses direct credentials with an account restriction and verifies the STS identity before planning and applying. The reader can inspect the entire `oconnor.dev` zone, SNS subscription details, IAM and KMS policies, and the MCP origin. Keep authenticated unsubscribe enabled. Review its resource ARNs when replacing resources. Never grant it role chaining. The administrator trusts only the Spacelift service account with the exact native PRODUCTION apply ID. Confirm independent PRODUCTION recovery access before changing trust.

Keep `TF_VAR_enable_production_apply=true` on `oconnordev` for writes. To suspend writes, set it to false and apply the reviewed detachment. Verify `Verified PRODUCTION plan identity` and `Verified PRODUCTION apply identity` on a fresh tracked run when changing credentials.

### Branch previews and credentials

Only `drumrollworld`, `oconnordev-resume`, `oconnordev-production`, `oconnordev-security`, `oconnordev-tools` and `oconnordev-gcp-google-auth` also accept `PROPOSED` runs with a nonempty branch other than `master`. A same-repository push can start a preview before a PR opens. Preview code can read the stack's state, dependency inputs and temporary planning credentials. Keep secrets, Spacelift role bindings and external state access off all preview stacks.

Google Auth uses the same native service account for both phases. Keep its [Google IAM grants](gcp-google-auth-discovery.md) read-only: previews can read project IAM membership, federation configuration and service account metadata. Applies require tracked `master` and manual approval. Before expanding access or activating federated credentials, restore `local.trusted_init` for `before_init` in `infra/spacelift/gcp-google-auth.tf` and discard stale runs.

Each site uses direct PRODUCTION credentials and verifies its read-only STS identity before planning. Applies require a manually approved tracked `master` run and the site's separate writer identity. Each role trusts only its own native attachment's external ID. Never grant the planner administrator access or role chaining.

The readers can list site bucket keys, not read object bodies. The Resume reader can list the entire shared `oconnor.dev` zone, including mail and MCP records. The writers can update existing site delivery, monitoring and bucket tags. DNS changes allow only `UPSERT` of the site's apex and www A/AAAA records, which can recreate a missing record but cannot explicitly delete one. IAM, DNSSEC, certificate changes, resource replacements, bucket security and object writes require separate review. Check the resource IDs in `infra/aws/production/drumroll-plan.tf` or `infra/aws/production/resume-plan.tf` against site state before changing a resource identity.

Keep `TF_VAR_enable_resume_apply=true` and `TF_VAR_enable_drumroll_apply=true` on `oconnordev`. To suspend writes, set the site's flag to false and apply the reviewed detachment. To suspend previews, remove the site's key from `local.preview_init` in `infra/spacelift/stacks.tf` and apply the reviewed controller change. Discard stale runs after changing access. If the admin guard blocks a legitimate run, the owner can correct the hook in stack settings before retrying reviewed `master`.

## Stack apply order

1. Apply `infra/spacelift` first to create or update the managed stack graph and AWS integration. PRODUCTION and both sites use separate planning and applying roles.
2. Apply `infra/aws/general` before `infra/aws/security`. For a fresh General stack with none of the gated audit resources in state, follow the audit enablement procedure below.
3. Apply `infra/aws/security` and verify the CloudTrail and Config destination buckets and policies before enabling the General audit writers.
4. Apply `infra/aws/tools` after Security; its AWS target consumes the Security gateway URL and ARN through Spacelift references. Apply `infra/aws/production` after TOOLS because the production CloudFront endpoint consumes the TOOLS output. Keep PRODUCTION's `TF_VAR_hermes_gateway_origin_hostname` wired from TOOLS's `tools_gateway_origin_hostname`; if that dependency is missing, gated CloudFront resources can plan for deletion.
5. Inspect every speculative plan for intended changes and no unexpected replacements; a merge does not itself apply infrastructure.

## Organization audit enablement and state safety

`enable_management_account_audit` defaults to `true`, which enables the management-account CloudTrail and Config resources. On a genuinely fresh General stack—with none of the gated resources present in state—set `TF_VAR_enable_management_account_audit=false` for its first apply so Organizations trusted access and delegated-administrator registration can be established before destination buckets exist. Confirm that the plan has no destroys for gated addresses. The delegated-administrator registrations must follow the Organizations resource so trusted access is enabled first.

After Security has created and verified both destination buckets and their delivery policies, set the flag to `true` on a fresh stack and re-plan General. Before applying, inspect the full plan and import any existing CloudTrail or Config resource that is absent from General state. Require no destroy/recreate of an existing audit resource. If a required destination bucket is absent, finish the Security apply first and re-plan General.

Do not set the flag to `false` on an established state as a temporary workaround: the variable gates resources with `count`, so changing it from one to zero plans their deletion. For the current General state, the organization trail is `aws_cloudtrail.organization[0]`; the Config recorder role, attachment, recorder, delivery channel, and recorder status are likewise managed at their `[0]` addresses. Re-read live state and the plan before changing this setting, and reconcile/import existing resources rather than replacing them.

## TOOLS account and GitHub Actions deployment

The live account is `OCONNORDEV-TOOLS` (`421680664125`); `infra/aws/accounts.json` is the repository source for its ID. Its Spacelift stack is managed by `infra/spacelift` and uses the OpenTofu root `infra/aws/tools`; preserve the existing stack and state rather than creating a replacement.

The deployment role chain is GitHub OIDC → `oconnordev-github-actions-broker` in TOOLS → the existing `oconnordev-site-deploy` role in PRODUCTION. The broker's trust is limited to `repo:andrewoconnor/oconnordev:environment:oconnordev-production` and `sts.amazonaws.com` audience, and its only permission is to assume that exact PRODUCTION role. Before applying TOOLS in a new environment, inspect account `421680664125` for the `https://token.actions.githubusercontent.com` provider and the broker role. If either already exists outside TOOLS state, import/reconcile it at `aws_iam_openid_connect_provider.github_actions` or `aws_iam_role.github_actions_broker` rather than attempting a duplicate create.

The GitHub repository-configuration stack gets `OCONNORDEV_TOOLS_GITHUB_ACTIONS_BROKER_ROLE_ARN` from the TOOLS output. Before its first apply in a new environment, check whether that Actions variable already exists outside OpenTofu state; if so, import it as `github_actions_variable.tools_github_actions_broker_role_arn` with provider ID `oconnordev:OCONNORDEV_TOOLS_GITHUB_ACTIONS_BROKER_ROLE_ARN` before applying. After a deployment-workflow change, run the site workflow on `master` and verify both role assumptions, S3 sync, and CloudFront invalidation; both workflows include their own workflow path in master-push triggers.


## Tested-artifact environment bootstrap

For a new environment, pause both deployment workflows until the owner has
completed and verified these gates. Environment protection must precede IAM
trust; workflow pause alone is not a security boundary. Inspect existing objects
and reconcile state instead of duplicating resources.

1. **Stage both GitHub environments before any IAM environment trust.** Use a
   separate, user-owned GitHub UI bootstrap in `andrewoconnor/oconnordev`:
   Settings → Environments. Create/inspect `oconnordev-production` and
   `drumrollworld-production`; select custom deployment branch policies
   ("Selected branches and tags"), allow exactly branch `master`, and require
   no tag policy or other branch pattern. Do not rely on workflow jobs to
   auto-create environments: an unprotected environment can issue an environment
   subject from a non-master ref. Do not enable environment IAM trust during the interval between creation and protection.
   Do not run the dependent repository stack yet: it consumes TOOLS and DrumrollWorld
   outputs, including the broker ARN. This separate bootstrap needs neither
   producer apply nor that ARN, so it avoids the dependency cycle. Record both
   environment names and master deployment-policy IDs for later state imports;
   do not create a replacement stack/state.
2. **Read back and test both environment gates before IAM changes.** Read both
   environments and all their deployment branch policies from GitHub; require
   `protected_branches=false`, `custom_branch_policies=true`, and exactly one
   branch policy named `master`, with no tags. For each environment, the user must
   test a non-master environment job with no AWS credentials or AssumeRole step:
   GitHub must reject it **before starting** a runner and obtaining an environment
   OIDC token. Also confirm a master job can pass the environment gate. Stop bootstrap
   if either readback or enforcement check fails; leave IAM unchanged. Offline
   locked-provider tests prove configuration, not live enforcement. AWS sees
   environment subjects, not the original ref. If environment trust is already
   active while a gate is unprotected, the user must first disable that IAM trust;
   pausing only the two deployment workflows is not a security boundary.
3. **Activate IAM environment trust only after both gates pass.** Review/apply
   `infra/spacelift` to wire `drumrollworld_tools_github_actions_broker_role_arn`
   into the existing repository configuration stack; keep its full run held until
   the producer applies below complete. Use only owner-reviewed revisions and plans. Then review/apply TOOLS: retain
   the existing OIDC provider and OConnorDev broker, restrict that broker to only
   `oconnordev-production` and OConnorDev's deploy role, and configure the dedicated
   DrumrollWorld environment broker with only its own AssumeRole target.
   Inspect/import existing out-of-state resources first. Next review/apply
   `drumrollworld`: trust only the dedicated DrumrollWorld broker with no repair GetObject grant. Review PRODUCTION's role: its exact existing
   OConnorDev broker principal stays unchanged. Keep hosting/runtime/CSP changes separate from identity bootstrap.
4. **Apply the full repository-configuration stack** only after producer outputs
   are available. Before applying, reconcile/import both bootstrapped environments
   at `github_repository_environment.site["oconnordev-production"]` and
   `github_repository_environment.site["drumrollworld-production"]`, and their
   recorded master policies at the corresponding
   `github_repository_environment_deployment_policy.master["<environment>"]`
   addresses, using the locked provider's documented import IDs. Require a plan
   preserving both environments and their master-only policies, not replacing or
   temporarily removing protection. Configure
   `DRUMROLLWORLD_TOOLS_GITHUB_ACTIONS_BROKER_ROLE_ARN` from the dedicated output; retain
   all five existing variables and their state addresses. Inspect/import any
   out-of-state variable rather than replace. Dedicated provider App permissions
   must be approved by the user; environment management requires its repository
   Environments write permission. Never borrow the Hermes App/PAT or broaden it
   automatically.
5. Read back both environment gates again and broker/deploy-role trusts/permissions;
   require exact repository/environment subjects and single-site targets. Stop
   if either environment lost its master-only protection during adoption.
6. Merge/re-enable workflows only after those checks. Verify same-run artifact
   upload/download, SHA256 verification before credentials, current-master gate,
   successful per-site role chain/publication/invalidation, and public metadata.

Rollback: pause workflows, review the intended trust/environment changes and
apply them as a user-owned operation, then merge a compatible workflow. Reverting
only IAM or only workflow subjects strands deployments. Application rollback is
a reviewed revert committed to master, not a rebuild of a stale queued run.

## Static-site ownership and recovery

`oconnordev-resume` uses `infra/aws/oconnordev`; the administrative stack is
`oconnordev`, not the resume workload. Both sites use the local
`infra/modules/static-site` module. PRODUCTION retains the shared zone,
certificate and DNSSEC resources used by the Hermes endpoint. Preserve state
ownership and inspect fresh plans before any owner-approved infrastructure change.
See [image recovery](drumrollworld-image-recovery.md) for external assets and
retention limits; versioning is not an independent backup.
