#!/usr/bin/env bash
set -Eeuo pipefail
export LC_ALL=C # byte-wise regex ranges; tr_TR collates i/I outside [a-z] and [A-Z]

umask 077

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly ROOT
readonly REMOTE_ENV="${CHAT2API_REMOTE_ENV:-${HOME}/.config/chat2api-web-gateway/remote-client.env}"
readonly STATE_DIR="${CHAT2API_STATE_DIR:-${HOME}/.local/state/chat2api-web-gateway}"
readonly RELEASE_TIMEOUT_SECONDS="${CHAT2API_RELEASE_TIMEOUT_SECONDS:-900}"

: "${COOLIFY_URL:?COOLIFY_URL is required}"
: "${COOLIFY_TOKEN:?COOLIFY_TOKEN is required}"
: "${COOLIFY_RESOURCE_UUID:?COOLIFY_RESOURCE_UUID is required}"
: "${CHAT2API_COMPOSE_PROJECT:?CHAT2API_COMPOSE_PROJECT is required}"
export -n COOLIFY_TOKEN

fail() {
  printf 'Chat2API release failed: %s\n' "$1" >&2
  if [[ -x "${ROOT}/scripts/ops/notify-operations.sh" ]]; then
    "${ROOT}/scripts/ops/notify-operations.sh" release failed >/dev/null 2>&1 || true
  fi
  exit 1
}

for command_name in curl docker flock git jq pnpm; do
  command -v "${command_name}" >/dev/null 2>&1 || fail "required command is unavailable: ${command_name}"
done

if [[ ! "${COOLIFY_URL}" =~ ^https://[^/?#]+$ ]] \
  && [[ ! "${COOLIFY_URL}" =~ ^http://(127\.0\.0\.1|localhost)(:[0-9]+)?$ ]]; then
  fail 'COOLIFY_URL must be an HTTPS origin or an HTTP loopback origin'
fi
[[ "${COOLIFY_RESOURCE_UUID}" =~ ^[A-Za-z0-9_-]+$ ]] || fail 'Coolify resource UUID is invalid'
[[ "${RELEASE_TIMEOUT_SECONDS}" =~ ^[0-9]+$ ]] || fail 'release timeout must be an integer'
[[ -f "${REMOTE_ENV}" && ! -L "${REMOTE_ENV}" ]] || fail 'remote client environment is missing'
[[ "$(stat -c '%u' "${REMOTE_ENV}")" == "$(id -u)" ]] || fail 'remote client environment owner is invalid'
[[ "$(stat -c '%a' "${REMOTE_ENV}")" == "600" ]] || fail 'remote client environment must have mode 0600'

install -d -m 0700 "${STATE_DIR}"
readonly RELEASE_LOCK="${STATE_DIR}/release.lock"
exec 9>"${RELEASE_LOCK}"
chmod 0600 "${RELEASE_LOCK}"
flock -n 9 || fail 'another release is already running'

cd -- "${ROOT}"
[[ -z "$(git status --porcelain)" ]] || fail 'working tree is not clean'
git fetch --quiet origin main
HEAD_SHA="$(git rev-parse HEAD)"
ORIGIN_MAIN_SHA="$(git rev-parse origin/main)"
readonly HEAD_SHA ORIGIN_MAIN_SHA
[[ "${HEAD_SHA}" == "${ORIGIN_MAIN_SHA}" ]] || fail 'HEAD is not the commit currently published at origin/main'

readonly manifest='compose.production.yaml'
definition=$(git show "${HEAD_SHA}:${manifest}" | docker compose -p chat2api-release-check -f - config --no-interpolate --no-env-resolution --format json)
release_image=$(jq -er '.services.gateway.image' <<< "$definition")
[[ "$release_image" =~ ^chat2api-web-gateway:([a-f0-9]{40})$ ]] || fail 'the manifest must select a full source SHA tag'
source_sha=${BASH_REMATCH[1]}
jq -e --arg sha "$source_sha" '
  (.services | keys) == ["gateway"] and .services.gateway.build == null and
  .services.gateway.pull_policy == "never" and .services.gateway.environment.SOURCE_COMMIT == $sha and
  (."x-chat2api-release".image_id | test("^sha256:[0-9a-f]{64}$")) and
  (."x-chat2api-release".digest | test("^sha256:[0-9a-f]{64}$"))
' <<< "$definition" >/dev/null || fail 'invalid production manifest or image identity'
git merge-base --is-ancestor "$source_sha" "$HEAD_SHA" || fail 'image source is not published on main'

mapfile -t current_containers < <(
  docker ps \
    --filter "label=com.docker.compose.project=${CHAT2API_COMPOSE_PROJECT}" \
    --filter status=running \
    --format '{{.ID}}'
)
[[ "${#current_containers[@]}" -eq 1 ]] || fail 'expected exactly one running production container'
readonly PREVIOUS_CONTAINER="${current_containers[0]}"
[[ "$(docker inspect --format '{{index .Config.Labels "coolify.applicationUuid"}}' "$PREVIOUS_CONTAINER")" == "$COOLIFY_RESOURCE_UUID" ]] || fail 'Coolify resource differs from the running application'
previous_volume=$(docker inspect --format '{{range .Mounts}}{{if and (eq .Destination "/data") (eq .Type "volume")}}{{.Name}}{{end}}{{end}}' "$PREVIOUS_CONTAINER")
[[ -n "$previous_volume" ]] || fail 'expected an existing SQLite data volume'
PREVIOUS_IMAGE="$(
  docker inspect --format '{{.Image}}' "${PREVIOUS_CONTAINER}"
)"
readonly PREVIOUS_IMAGE
printf '%s\t%s\t%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  "${HEAD_SHA}" \
  "${PREVIOUS_IMAGE}" \
  > "${STATE_DIR}/release.previous-image"
chmod 0600 "${STATE_DIR}/release.previous-image"

release_root="${HOME}/.local/share/chat2api-web-gateway/operations/releases"
install -d -m 0700 "$release_root"
release_dir=$(mktemp -d "$release_root/$(date -u +%Y%m%dT%H%M%SZ)-${HEAD_SHA}.XXXXXXXX")
secret_dir="${HOME}/.config/chat2api-web-gateway/releases/$(basename "$release_dir")"
COOLIFY_TOKEN="$COOLIFY_TOKEN" "${ROOT}/scripts/ops/capture-compose.sh" "$PREVIOUS_CONTAINER" "$release_dir/previous" "$secret_dir/previous.env" "${CHAT2API_CAPTURE_ENV:-$STATE_DIR/current-release/deployed/.env}"

pnpm check
tested_id=$(docker image inspect --format '{{.Id}}' "$release_image") || fail 'the tested image is missing on this Docker host'
tested_digest=$(docker image inspect --format '{{index .Descriptor "digest"}}' "$tested_id")
[[ "$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$tested_id")" == "$source_sha" ]] || fail 'image revision differs from the manifest'
jq -e --arg id "$tested_id" --arg digest "$tested_digest" '."x-chat2api-release" | .image_id == $id and .digest == $digest' <<< "$definition" >/dev/null || fail 'local image differs from the published OCI identity'
CHAT2API_SMOKE_IMAGE="$tested_id" pnpm smoke:container
git show "${HEAD_SHA}:$manifest" > "$release_dir/source.compose.yaml"
git show "${HEAD_SHA}:compose.release.yaml" > "$release_dir/image.override.yaml"
jq -n --arg sha "$source_sha" --arg manifest "$HEAD_SHA" --arg id "$tested_id" --arg digest "$tested_digest" \
  --arg compose "$(sha256sum "$release_dir/source.compose.yaml" | cut -d' ' -f1)" \
  --arg overlay "$(sha256sum "$release_dir/image.override.yaml" | cut -d' ' -f1)" \
  '{revision:$sha,manifest_revision:$manifest,tested_image_id:$id,tested_digest:$digest,compose_sha256:$compose,
    override_sha256:$overlay,local_smoke:"passed",rollback:"previous/runtime.json"}' > "$release_dir/candidate.json"

# Coolify loads this file from its pinned Git commit during deployment. Its
# cached docker_compose_raw can still describe the previously deployed commit.
if ! curl --silent --show-error --fail --connect-timeout 10 --max-time 30 --config - <<EOF | \
  jq -e --arg uuid "$COOLIFY_RESOURCE_UUID" --arg sha "$HEAD_SHA" --arg path "/$manifest" '
    .uuid == $uuid and .build_pack == "dockercompose" and .git_branch == "main" and
    .git_commit_sha == $sha and .docker_compose_location == $path and
    (.docker_compose_custom_start_command // "") == "" and (.docker_compose_custom_build_command // "") == ""
  ' >/dev/null
url = "${COOLIFY_URL}/api/v1/applications/${COOLIFY_RESOURCE_UUID}"
header = "Authorization: Bearer ${COOLIFY_TOKEN}"
EOF
then
  fail 'configure Coolify to deploy the published main commit and production manifest'
fi

CHAT2API_COMPOSE_PROJECT="${CHAT2API_COMPOSE_PROJECT}" \
CHAT2API_STATE_DIR="${STATE_DIR}" \
"${ROOT}/scripts/ops/run-production-backup.sh"

http_status="$(
  curl \
    --silent \
    --show-error \
    --output "$release_dir/deploy-response.json" \
    --write-out '%{http_code}' \
    --connect-timeout 10 \
    --max-time 30 \
    --request POST \
    --config - <<EOF
url = "${COOLIFY_URL}/api/v1/deploy?uuid=${COOLIFY_RESOURCE_UUID}&force=false"
header = "Authorization: Bearer ${COOLIFY_TOKEN}"
header = "Accept: application/json"
EOF
)"
[[ "${http_status}" == "200" || "${http_status}" == "201" || "${http_status}" == "202" ]] \
  || fail "Coolify rejected the deployment with HTTP ${http_status}"
deployment=$(jq -er --arg uuid "$COOLIFY_RESOURCE_UUID" '.deployments[] | select(.resource_uuid == $uuid) | .deployment_uuid | strings | select(test("^[A-Za-z0-9_-]+$"))' "$release_dir/deploy-response.json") || fail 'Coolify did not identify this deployment'

deadline="$(( $(date +%s) + RELEASE_TIMEOUT_SECONDS ))"
new_container=""
while (( $(date +%s) < deadline )); do
  deploy_status=$(curl --silent --show-error --fail --connect-timeout 5 --max-time 10 --config - <<EOF | jq -er '.status'
url = "${COOLIFY_URL}/api/v1/deployments/${deployment}"
header = "Authorization: Bearer ${COOLIFY_TOKEN}"
EOF
  ) || deploy_status=unknown
  case "$deploy_status" in failed|cancelled|canceled) fail "Coolify deployment $deploy_status";; esac
  mapfile -t candidate_containers < <(
    docker ps \
      --filter "label=com.docker.compose.project=${CHAT2API_COMPOSE_PROJECT}" \
      --filter status=running \
      --format '{{.ID}}'
  )
  if [[ "${#candidate_containers[@]}" -eq 1 && "${candidate_containers[0]}" != "${PREVIOUS_CONTAINER}" ]]; then
    candidate_health="$(
      docker inspect --format '{{if .State.Health}}{{.State.Health.Status}}{{end}}' \
        "${candidate_containers[0]}"
    )"
    if [[ "${candidate_health}" == "healthy" && "$deploy_status" == "finished" ]]; then
      new_container="${candidate_containers[0]}"
      break
    fi
  fi
  sleep 5
done
[[ -n "${new_container}" ]] || fail 'new production container did not become healthy before timeout'

[[ "$(docker inspect --format '{{range .Mounts}}{{if and (eq .Destination "/data") (eq .Type "volume")}}{{.Name}}{{end}}{{end}}' "$new_container")" == "$previous_volume" ]] || fail 'running storage differs from the previous data volume'
COOLIFY_TOKEN="$COOLIFY_TOKEN" "${ROOT}/scripts/ops/capture-compose.sh" "$new_container" "$release_dir/deployed" "$secret_dir/deployed.env" "$secret_dir/previous.env"
jq -e --arg id "$tested_id" --arg digest "$tested_digest" --arg sha "$source_sha" \
  '.image_id == $id and .image_digest == $digest and .revision == $sha' \
  "$release_dir/deployed/runtime.json" >/dev/null || fail 'running image differs from the accepted candidate'
docker compose --env-file "$secret_dir/deployed.env" -p "$CHAT2API_COMPOSE_PROJECT" -f "$release_dir/deployed/compose.yaml" config --format json | \
  jq -e --arg image "$release_image" --arg sha "$source_sha" '
    .services.gateway | .image == $image and .build == null and .pull_policy == "never" and
    .environment.SOURCE_COMMIT == $sha and ((.ports // []) | length == 0)
  ' >/dev/null || fail 'deployed service does not match the published image, revision or port policy'

node --env-file="${REMOTE_ENV}" scripts/remote-smoke.mjs
"${ROOT}/scripts/ops/check-production-health.sh"

jq -n --arg at "$(date -u +%FT%TZ)" --arg sha "$source_sha" --arg manifest "$HEAD_SHA" --arg deployment "$deployment" \
  --arg container "$new_container" --arg id "$tested_id" --arg digest "$tested_digest" \
  '{accepted_at:$at,revision:$sha,manifest_revision:$manifest,coolify_deployment:$deployment,container:$container,image_id:$id,digest:$digest,
    health:"passed",remote_smoke:"passed",deployed:"deployed/runtime.json",rollback:"previous/runtime.json"}' \
  > "$release_dir/accepted.json"

printf '%s\t%s\t%s\n' \
  "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
  "${HEAD_SHA}" \
  "${new_container}" \
  > "${STATE_DIR}/release.last-success"
chmod 0600 "${STATE_DIR}/release.last-success"
ln -sfnT -- "$release_dir" "${STATE_DIR}/current-release"

if [[ -x "${ROOT}/scripts/ops/notify-operations.sh" ]]; then
  "${ROOT}/scripts/ops/notify-operations.sh" release succeeded >/dev/null 2>&1 || true
fi
printf 'Chat2API release succeeded for application %s and manifest %s\n' "$source_sha" "$HEAD_SHA"
