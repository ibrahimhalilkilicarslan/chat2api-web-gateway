# Gateway decisions

## GW-01 · 2026-12-04 · Migration authority

The operator selected a local checkpoint for both public repositories.
Keep review commits and verified bundles locally. The previous Coolify
placement and request-size approvals applied to those individual changes.
A new deployment, service recreation, credential change or provider inference
test requires its own authorization.

## GW-02 · 2026-12-04 · Gateway and Connector ownership

The gateway owns the OpenAI HTTP/SSE contract, authentication, account vault,
SQLite and admin API. The standalone Connector owns the local confirmation UI
and dedicated browser session. Keep native pairing compatible with
`c2a-ds-native-v1` and the published v0.2.0 prerelease. A new Connector
download requires its platform acceptance, signing and published checksums.

## GW-03 · 2026-12-04 · Recovery and release evidence

Use an archived Git tree to build each release candidate. Accept production
only against the tested OCI identity, replayable Compose service hash,
previous runtime record and completed checks. An exact image remains a valid
rollback target when its historical source revision is unknown.

Inline image/PDF parts in chat requests reach the existing provider upload
path. The current controls validate type, magic bytes and size. Account
import accepts a structured encrypted JSON bundle. The existing inline flow
is eligible for a separately planned scanner migration under the shared
ClamAV contract. Introducing a new upload path requires that contract.

## GW-04 · 2026-12-06 · Gateway publication and conversation retention

The operator authorized publishing the reviewed Gateway source and deployment
definition to public `main`, deploying this release through Coolify, and
issuing a models-only monitoring key. The Connector keeps its existing
release and local checkpoint. The Gateway preserves provider conversations
when a request completes, a lease expires or a credential changes. Provider
account restrictions continue to apply.

## GW-05 · 2026-12-18 · Security refresh release

The operator authorized closing the 18 December image findings through the
established test and Coolify release, with brief downtime accepted. The
release keeps the existing container hardening, service, volume and
environment. The runtime image ships Node.js without npm and applies
current Debian security updates at build time. Replacing the Debian slim
base with a smaller image, such as distroless, requires a separate operator
decision.

## GW-06 · 2026-12-22 · Gateway security release

The operator authorized publishing the reviewed Gateway security fix to
public `main` and deploying it through the existing Coolify process with
a brief interruption. Retain the single replica, routing, data volume
and credentials. Keep the companion Connector work local. Provider
inference remains outside this release.

## GW-07 · 2026-12-30 · Gateway dependency release

The owner requested an update and production release of the Gateway.
Use the established main branch and Coolify process for the Axios fix.
Preserve routing, storage, credentials, the single replica and the current
Connector distribution. Provider inference remains outside this release.
