# Gateway checkpoint · 2026-12-22

The production manifest selects application commit `9b57da9`. Its
digest-pinned Node.js 26.15.1 image fixes CVE-2026-143945. Both image
stages share the same base. The runtime applies Debian security updates
and ships no npm. The pnpm 12.30.1 frozen install, all 180 tests, full
dependency audit and isolated image smoke passed. The smoke checks the
running Node version and bounds both test containers.

Trivy 0.77.0 with the 21 December database reports the same 10 high or
critical Debian package records across seven CVEs as in the previous
image. None has an available package fix. See the Debian tracker for
the MiniZip build exclusion in CVE-2023-45853.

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
