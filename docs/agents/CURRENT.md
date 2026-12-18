# Gateway checkpoint · 2026-12-18

Application commit `94f9ae4` closes the 18 December image and lockfile
findings. It runs Node.js 26.15.0 on the digest-pinned bookworm-slim base,
applies current `bookworm-security` updates and removes npm from the
runtime. Patched development packages clear every high and critical
lockfile finding. Tests passed with Node 26.15.0 and pnpm 12.25.1: 180 unit
tests, the isolated container smoke and GitHub CI.

Candidate image `sha256:972c79a420f0…` (revision `94f9ae4`) is built on the
deployment host. Trivy 0.77.0 with the 18 December database reports 10 high
or critical records in it, none with an available fix. The running image
had 50 such records. The production manifest pins the candidate. Each
DeepSeek completion still opens a separate provider conversation.

Deployment status: `scripts/ops/release-coolify.sh` waits for a valid
credential in the private Coolify client environment before it pins and
deploys the manifest revision. Production still runs `4673cad2150c`
(revision `68f805d`), which remains the rollback target. After the release,
check the newest private `accepted.json`.

Open suggestion: `gcr.io/distroless/nodejs26-debian13` reports no high or
critical OS records. It needs a tini replacement, shell-free operations and
a pinned Node version. Apply it only with a separate operator decision
(GW-05). See `docs/deployment.md`, `docs/operations.md` and
`docs/agents/DECISIONS.md`.
