# Gateway checkpoint · 2026-12-04

The local migration branch includes both previously published compatibility
commits, the reviewed operations changes and the shared toolchain pins.
Use `mise exec -- pnpm check`. Node 26.14.0, pnpm 12.25.1 and the native
better-sqlite3 module passed the local gateway checks.

The original working tree edits and Git refs have verified private recovery
copies. The November production configuration reproduces the running
container's Compose hash. The existing image has an archived OCI index and
a rollback tag. Its source revision is unproven. A restored online SQLite
snapshot passed integrity, foreign keys, credential authentication and the
gateway readiness and models checks in an isolated network namespace.

The gateway returned provider business-code and cancellation errors in its
bounded activity history. Production health monitoring also reports an
authenticated model-list failure. Use a request ID and UTC time for incident
correlation. Keep account operations separate from infrastructure checks.

The operator selected local delivery. Follow the production authority and
protocol decisions before promotion. The canonical checkout remains the
active workspace. The combined delivery report records build, smoke, and
recovery evidence and outstanding acceptance items.
