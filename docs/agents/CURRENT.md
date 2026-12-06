# Gateway checkpoint · 2026-12-06

Application commit `68f805d` preserves conversations in the DeepSeek account.
Lease expiry, cancellation and credential replacement discard only local
references. A validated replacement for a rejected session restores routing.
The adapter and pool regressions use a simulated provider. All 180 tests and
the isolated container acceptance passed with Node 26.14.0 and pnpm 12.25.1.

The Gateway operator chose GitHub main and Coolify for this release. The
production manifest pins the application's source SHA, image ID and OCI
digest. The separate manifest commit controls deployment. Check the latest
private `accepted.json` for the running identity and the exact rollback
target. The production manifest sets `CHAT2API_DEEPSEEK_SESSION_TTL_MS=0`
so each DeepSeek completion opens a separate conversation. Operational
monitoring uses a models-only API key for the external readiness,
authentication and model-list checks.

The original Git work and the previous production image have verified private
recovery copies. The earlier image's source revision is unproven. Encrypted
online SQLite backups passed isolated restore, integrity and foreign-key
checks. See `docs/deployment.md`, `docs/operations.md` and the ownership and
authorization decisions in `docs/agents/DECISIONS.md`.
