# Coolify Deployment

## Preflight

1. Run `pnpm check`.
2. Validate `docker compose -f compose.yaml -f compose.local.yaml config` with
   disposable values.
3. Build an immutable image and run `pnpm smoke:container`.
4. Confirm only `/data` is writable and persistent.
5. Confirm no source, `.env`, backup directory, or Docker socket is mounted.

## Required secrets

- `CHAT2API_MASTER_KEY`: base64-encoded 32 random bytes
- `CHAT2API_BOOTSTRAP_API_KEY`: at least 32 random characters
- `CHAT2API_ADMIN_TOKEN`: at least 32 random characters
- `CHAT2API_SESSION_SECRET`: at least 32 random characters
- `CHAT2API_ADMIN_ORIGINS`: comma-separated exact HTTPS origins
- `CHAT2API_ADMIN_HOSTS`: comma-separated exact admin request hostnames
- `CHAT2API_TRUST_PROXY`: bounded proxy hop count, normally `1`

Operational limits include:

- `CHAT2API_REQUEST_TIMEOUT_MS`
- `CHAT2API_FIRST_BYTE_TIMEOUT_MS`
- `CHAT2API_STREAM_IDLE_TIMEOUT_MS`
- `CHAT2API_ACCOUNT_HEALTH_INTERVAL_MS` (`0` disables scheduled checks)
- `CHAT2API_ACCOUNT_CONCURRENCY` (DeepSeek web accounts default to one active request)
- `CHAT2API_ACCOUNT_USAGE_WINDOW_MS` (default `900000`; account limits recover gradually)
- `CHAT2API_BACKGROUND_USAGE_RESERVE` (usage slots kept for foreground requests)
- `CHAT2API_QUEUE_MAX_DEPTH` and `CHAT2API_QUEUE_TIMEOUT_MS`
- `CHAT2API_DEEPSEEK_SESSION_TTL_MS` (the production manifest pins this to `0`)
- global concurrency, RPM, and daily quota variables

Store all real values only in Coolify secret configuration. Unrestricted
`CHAT2API_TRUST_PROXY=true` is rejected.

## Coolify configuration

- Build from `Dockerfile` or `compose.yaml`.
- Route HTTPS to container port `8080`; do not publish an extra host port.
- Mount one persistent volume at `/data`.
- Keep one running replica.
- Use `/health/ready` for readiness.
- Restrict `/admin/` at the network or identity-aware proxy layer and configure
  a dedicated exact admin hostname where possible.
- Never mount the Docker socket.

### Existing production placement

The October 2026 move changed the Coolify project and environment that own
the existing gateway. The service and persistent volume kept their identities.
Keep the exact placement IDs and rollback command in the restricted host
record. A successful readiness response measures the gateway and SQLite.
Account availability and JSON/SSE inference require separate acceptance.

Each DeepSeek completion opens a fresh provider conversation in production.
Clients continuing a conversation send the relevant history in the OpenAI
`messages` array. The gateway preserves the conversations in the DeepSeek account.

After deployment, create/update the DeepSeek web account through the HTTPS admin
console, run its credential-only health check, then perform one explicit
non-stream and stream smoke with non-sensitive prompts.

## Rollback

1. Preserve the previous immutable image.
2. Create and verify an online SQLite backup before change.
3. Deploy without changing `CHAT2API_MASTER_KEY`.
4. If health or smoke fails, restore the prior image first.
5. Restore data only when a schema/data fault is proven.

Never replace the persistent volume with an empty directory during rollback.

## Release identity and acceptance

Build the candidate from a Git commit with `scripts/ops/build-release-image.sh HEAD`. The builder archives the committed tree and labels the runtime image
with the full revision. Use the resulting SHA tag and OCI digest for the smoke
test. Store the platform-specific image descriptor on the same Docker host.

The runtime stage starts from the digest-pinned Node image named by
`.node-version` and applies the current Debian `bookworm-security` updates
during each build. A rebuild of the same commit can therefore contain newer
Debian packages; the recorded image ID identifies the tested result. The
runtime keeps only `node`: npm, npx and their bundled packages are removed,
and `pnpm smoke:container` fails if they return or if the runtime Node.js
version differs from `.node-version`. On the shared host, run the build
through a memory-capped BuildKit builder selected with `BUILDX_BUILDER`, so
the tests and bundling inside the build stay within the job budget.

After testing the image on the deployment host, record its full source SHA
in the image tag and `SOURCE_COMMIT` in `compose.production.yaml`. Record
the Docker image ID and OCI digest under `x-chat2api-release`. Publish this
manifest on `main`. Its Git commit identifies the deployment definition. The
image label identifies the earlier commit containing the application code.
The host retains that image for deployment and recovery.

In the existing Coolify Git application, select `/compose.production.yaml`
and pin the Git commit to the published manifest revision. Keep the existing
resource, volume, routing and environment. The production manifest runs the
local image with `pull_policy: never`. Local development uses `compose.yaml`.

Run `scripts/ops/release-coolify.sh` with the existing private Coolify client
environment and Compose project. Load credentials with a dotenv parser.
The command checks the published manifest, source ancestry, OCI identity,
local checks and container smoke before requesting a Coolify deployment. Each attempt creates a private
directory under `~/.local/share/chat2api-web-gateway/operations/releases/`.
It records the candidate, retains the previous image under a rollback tag,
and copies the actual Compose inputs. Environment values live under
`~/.config/chat2api-web-gateway/releases/`. Capturing each service requires
its Compose file and its original working directory's `.env` to reproduce
the container's effective configuration hash. When Coolify removes its
temporary checkout, the capture uses the application's generated Compose,
the last protected environment and the running container's release metadata.
For a separately rotated configuration set `CHAT2API_CAPTURE_ENV` to the
current owner-only environment file. A capture passes only when replay
matches the running service's configuration hash.

A deployment earns `accepted.json` only after the healthy container matches
the candidate revision, image ID and OCI digest, its Compose input reproduces
its service hash, and the configured remote and host checks pass. Set a remote
inference smoke model only for a separately approved provider test.

For rollback, read the project and rollback tag from `previous/runtime.json`
and verify the local tag still resolves to its recorded image ID. Select the
prior retained configuration in Coolify. An approved same-host recovery can
also use the saved manifest with the versioned image-only override:

```bash
export CHAT2API_RELEASE_IMAGE="$(jq -er .rollback_tag "$release/previous/runtime.json")"
project="$(jq -er .project "$release/previous/runtime.json")"
test "$(docker image inspect -f '{{.Id}}' "$CHAT2API_RELEASE_IMAGE")" = \
  "$(jq -er .image_id "$release/previous/runtime.json")" || exit 1
docker compose --env-file "$release/previous/.env" -p "$project" -f "$release/previous/compose.yaml" \
  -f "$release/image.override.yaml" config -q
docker compose --env-file "$release/previous/.env" -p "$project" -f "$release/previous/compose.yaml" \
  -f "$release/image.override.yaml" up -d --no-build --pull never --no-deps gateway
```

Use the same project and volume throughout. Recheck the running image,
readiness and API authentication after rollback. SQLite restore is a separate
recovery decision.
