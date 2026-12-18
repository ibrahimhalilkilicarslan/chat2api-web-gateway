#!/usr/bin/env bash
# Build exactly the committed tree. Untracked files and credentials are outside the context.
set -euo pipefail
export LC_ALL=C # byte-wise regex ranges; tr_TR collates i/I outside [a-z] and [A-Z]
root=$(git -C "$(dirname -- "$0")" rev-parse --show-toplevel)
sha=$(git -C "$root" rev-parse --verify "${1:-HEAD}^{commit}")
image="chat2api-web-gateway:$sha"
git -C "$root" archive "$sha" | docker build --build-arg "VCS_REF=$sha" --tag "$image" -
actual=$(docker image inspect --format '{{index .Config.Labels "org.opencontainers.image.revision"}}' "$image")
[[ "$actual" == "$sha" ]]
docker image inspect --format 'id={{.Id}} digest={{index .Descriptor "digest"}} revision={{index .Config.Labels "org.opencontainers.image.revision"}}' "$image"
