# Gateway checkpoint · 2026-12-18

Production runs application commit `94f9ae4` from manifest `30afc1c`,
accepted on 18 December 2026 through `scripts/ops/release-coolify.sh`. The
image runs Node.js 26.15.0 on the digest-pinned bookworm-slim base, applies
current `bookworm-security` updates and ships no npm. Patched development
packages clear every high and critical lockfile finding. Tests passed with
Node 26.15.0 and pnpm 12.25.1: 180 unit tests, the isolated container smoke,
GitHub CI, the remote smoke and the host health check.

Trivy 0.77.0 with the 18 December database reports 10 high or critical
records in the running image, none with an available fix. The previous
image had 50 such records. The previous image remains on the host as the
rollback target; check the newest private `accepted.json` and its
`previous/runtime.json`. Each DeepSeek completion still opens a separate
provider conversation.

Host operations scripts export `LC_ALL=C`; the host default locale
`tr_TR.UTF-8` otherwise breaks their `[A-Za-z]` validation. The installed
cron copies predate this line and pick it up at the next
`install-host-operations.sh` run.

Open suggestion: `gcr.io/distroless/nodejs26-debian13` reports no high or
critical OS records. It needs a tini replacement, shell-free operations and
a pinned Node version. Apply it only with a separate operator decision
(GW-05). See `docs/deployment.md`, `docs/operations.md` and
`docs/agents/DECISIONS.md`.
