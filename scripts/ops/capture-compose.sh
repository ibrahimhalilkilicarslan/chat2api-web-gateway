#!/usr/bin/env bash
# Capture the single-service Coolify Compose layout used by this gateway.
set -euo pipefail
export LC_ALL=C # byte-wise regex ranges; tr_TR collates i/I outside [a-z] and [A-Z]
umask 077
export -n COOLIFY_TOKEN
[[ $# == 3 || $# == 4 ]] || { echo 'usage: capture-compose.sh CONTAINER NEW_DIRECTORY NEW_SECRET_ENV_PATH [REFERENCE_ENV]' >&2; exit 2; }
container=$1
destination=$2
secret_env=$3
[[ "$destination" == /* && "$secret_env" == /* && ! -e "$secret_env" && ! -L "$secret_env" ]]
label() {
  docker inspect --format "{{index .Config.Labels \"com.docker.compose.$1\"}}" "$container"
}
[[ $(label service) == gateway ]]
project=$(label project)
working=$(label project.working_dir)
source_file=$(label project.config_files)
actual_hash=$(label config-hash)
[[ "$source_file" == /* && "$source_file" != *,* && "$actual_hash" =~ ^[0-9a-f]{64}$ ]]
install -d -m 0700 "$(dirname -- "$secret_env")"
mkdir -m 0700 -- "$destination"
staging=$(mktemp -- "$(dirname -- "$secret_env")/.capture.XXXXXXXX")
trap 'rm -f -- "$staging"' EXIT
if [[ -r "$source_file" && -r "$working/.env" ]]; then
  install -m 0400 -- "$source_file" "$destination/compose.yaml"
  cat -- "$working/.env" > "$staging"
else
  [[ -n ${4:-} && -r $4 ]] || { echo 'Expected private reference environment for managed Compose' >&2; exit 1; }
  [[ $(docker inspect --format '{{index .Config.Labels "coolify.applicationUuid"}}' "$container") == "$project" ]]
  COOLIFY_TOKEN="${COOLIFY_TOKEN:?Coolify access required for managed inputs}" node "$(dirname -- "$0")/capture-managed-inputs.mjs" "$container" "$project" "$4" "$destination/compose.yaml" "$staging"
fi
ln -s -- "$staging" "$destination/.env"
replayed=$(docker compose --env-file "$staging" -p "$project" -f "$destination/compose.yaml" config --hash gateway)
[[ "$replayed" == "gateway $actual_hash" ]] || { echo 'Stored Compose inputs do not reproduce the running service hash' >&2; exit 1; }
ln -- "$staging" "$secret_env"
ln -sfn -- "$secret_env" "$destination/.env"
image_id=$(docker inspect --format '{{.Image}}' "$container")
digest=$(docker image inspect --format '{{index .Descriptor "digest"}}' "$image_id")
revision=$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image_id")
[[ "$image_id" =~ ^sha256:[0-9a-f]{64}$ && "$digest" =~ ^sha256:[0-9a-f]{64}$ ]]
[[ "$revision" =~ ^[0-9a-f]{40}$ ]] || revision=''
rollback_tag="chat2api-web-gateway:rollback-${image_id#sha256:}"
docker image tag "$image_id" "$rollback_tag"
file_hash=$(sha256sum "$destination/compose.yaml" | cut -d' ' -f1)
jq -n --arg project "$project" --arg container "$container" --arg image "$image_id" \
  --arg digest "$digest" --arg revision "$revision" --arg tag "$rollback_tag" \
  --arg compose "$file_hash" --arg effective "$actual_hash" \
  '{project:$project,container:$container,image_id:$image,image_digest:$digest,
    revision:(if $revision=="" then null else $revision end),rollback_tag:$tag,
    compose_sha256:$compose,service_config_hash:$effective}' > "$destination/runtime.json"
chmod 0400 "$destination/runtime.json"
chmod 0500 "$destination"
