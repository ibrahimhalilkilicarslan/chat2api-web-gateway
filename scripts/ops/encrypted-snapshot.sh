#!/usr/bin/env bash
# Linux Docker host. The helper uses the selected gateway image and its SQLite ABI.
set -euo pipefail
export LC_ALL=C # byte-wise regex ranges; tr_TR collates i/I outside [a-z] and [A-Z]
umask 077

usage() {
  echo 'usage: encrypted-snapshot.sh backup CONTAINER ARCHIVE.gpg KEYFILE | verify IMAGE_ID ARCHIVE.gpg KEYFILE' >&2
  exit 2
}
[[ $# == 4 ]] || usage
operation=$1
source_id=$2
archive=$3
key=$4
[[ -f "$key" && ! -L "$key" && -s "$key" && $(stat -c '%u:%a' "$key") == "$(id -u):600" ]] || {
  echo 'Expected an owner-only recovery key file (0600)' >&2
  exit 1
}
gpg_args=(--batch --no-symkey-cache --pinentry-mode loopback --passphrase-file "$key")
helper=(docker run --rm --pull=never --network none --log-driver none --read-only
  --user 10001:10001 --cap-drop ALL --security-opt no-new-privileges
  --pids-limit 64 --memory 512m --cpus 1
  --tmpfs /data:rw,noexec,nosuid,nodev,size=256m,mode=0700,uid=10001,gid=10001)

verify() {
  local image=$1 ciphertext=$2
  gpg "${gpg_args[@]}" --decrypt "$ciphertext" |
    "${helper[@]}" -i --entrypoint /bin/sh "$image" -ec '
      umask 077
      cat > /data/restored.sqlite
      exec node -e '\''
        const Database = require("better-sqlite3")
        const db = new Database("/data/restored.sqlite", { readonly: true, fileMustExist: true })
        const integrity = db.pragma("integrity_check")
        if (integrity.length !== 1 || integrity[0].integrity_check !== "ok") process.exit(1)
        if (db.pragma("foreign_key_check").length) process.exit(1)
        for (const table of ["accounts", "providers", "api_keys", "api_key_daily_usage", "request_logs", "audit_logs", "settings"]) {
          db.prepare("SELECT 1 FROM " + table + " LIMIT 1").get()
        }
        const schema = db.prepare("SELECT max(version) AS version FROM schema_migrations").get()
        if (!Number.isSafeInteger(schema.version) || schema.version < 1) process.exit(1)
        db.close()
        console.log("Restored SQLite integrity and foreign keys OK, schema " + schema.version)
      '\''
    '
}

case "$operation" in
  backup)
    [[ ! -e "$archive" && ! -L "$archive" ]]
    [[ $(docker inspect --format '{{index .Config.Labels "com.docker.compose.service"}}' "$source_id") == gateway ]]
    image=$(docker inspect --format '{{.Image}}' "$source_id")
    volume=$(docker inspect --format '{{range .Mounts}}{{if and (eq .Destination "/data") (eq .Type "volume")}}{{.Name}}{{end}}{{end}}' "$source_id")
    [[ "$image" =~ ^sha256:[0-9a-f]{64}$ && "$volume" =~ ^[a-zA-Z0-9][a-zA-Z0-9_.-]*$ ]]
    staging=$(mktemp -d -- "$(dirname -- "$archive")/.encrypted-snapshot.XXXXXXXX")
    trap 'rm -rf -- "$staging"' EXIT
    "${helper[@]}" --mount "type=volume,source=$volume,target=/source,readonly,volume-nocopy" \
      --entrypoint /bin/sh "$image" -ec '
        node /app/scripts/backup-sqlite.mjs --database /source/chat2api.sqlite --output /data/snapshot.sqlite >&2
        exec cat /data/snapshot.sqlite
      ' | gpg "${gpg_args[@]}" --symmetric --cipher-algo AES256 --output "$staging/snapshot.gpg"
    verify "$image" "$staging/snapshot.gpg"
    # Publish a verified file exclusively, even if another backup completed meanwhile.
    ln -- "$staging/snapshot.gpg" "$archive"
    ;;
  verify)
    [[ "$source_id" =~ ^sha256:[0-9a-f]{64}$ && -f "$archive" ]]
    verify "$source_id" "$archive"
    ;;
  *) usage ;;
esac
