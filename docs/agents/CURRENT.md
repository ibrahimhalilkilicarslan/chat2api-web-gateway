# Gateway checkpoint · 2026-12-30

The production manifest selects application commit `dc10f38`.
Axios 1.23.0 replaces 1.21.1. Node.js 26.15.1 and pnpm 12.30.1 stay pinned.
The frozen install, all 180 tests, full dependency audit, license and
security checks and isolated image smoke passed. The previous manifest
`99c03b1` selects `9b57da9`. Verify actual deployment against the
private acceptance record before treating a new revision as live.

Verify deployment using the private `current-release/accepted.json` and
the running image ID. The 18 December release used source `94f9ae4`
and manifest `30afc1c`. Keep the prior image for recovery as described
in `previous/runtime.json`. Each DeepSeek completion still opens a
separate provider conversation.

Host operations scripts export `LC_ALL=C`; the host default locale
`tr_TR.UTF-8` otherwise breaks their `[A-Za-z]` validation. The installed
cron copies predate this line and pick it up at the next
`install-host-operations.sh` run.

Open suggestion: `gcr.io/distroless/nodejs26-debian13` reports no high or
critical OS records. It needs a tini replacement, shell-free operations and
a pinned Node version. Apply it only with a separate operator decision
(GW-05). See `docs/deployment.md`, `docs/operations.md` and
`docs/agents/DECISIONS.md`.
