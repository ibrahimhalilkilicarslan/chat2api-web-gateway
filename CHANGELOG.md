# Changelog

## Unreleased

### Security

- Update Axios to 1.23.0 for GHSA-4vhc-5rcx-96xx and GHSA-7fv8-vcrp-2rqm.
  The gateway keeps its existing provider and session policy.

- Pin both image stages and local development to Node.js 26.15.1 to fix
  CVE-2026-143945 in JSON parsing. Use pnpm 12.30.1 for the tarball
  handling fix in GHSA-pr7v-3fmr-r8wp.
- Update ESLint and typescript-eslint to remove the affected minimatch 10
  dependency from development tools.
- Apply current Debian `bookworm-security` updates in the runtime image
- Remove npm, npx and their bundled `tar` from the runtime image; the container
  smoke test now rejects a runtime package manager or a Node.js version that
  differs from `.node-version`
- Update the development toolchain to patched `vite` 8.1.7, `vitest` 4.1.12,
  `concurrently` 10.0.7, `cross-spawn` 7.1.2, `shell-quote` 1.12.0 and
  `source-map-js` 1.3.0, and the production `semver` path to 7.8.6

### Fixed

- Host operations scripts run their input validation in the C locale; under
  `tr_TR.UTF-8` the `[A-Za-z]` ranges rejected valid Coolify UUIDs, Docker
  volume names and event names containing `i`. `pnpm ops:check` enforces it

## 2.2.1 - 2026-07-30

### Security

- Pin the Vite development server to patched `esbuild` 0.28.1, avoiding the
  Windows-only path traversal issue in older `servedir` implementations
- Replace the unmaintained `tsup` wrapper with the pinned `esbuild` build API,
  removing the remaining vulnerable development-only dependency path
- Refresh GitHub Actions runtimes and enable GitHub CodeQL default setup

## 2.2.0 - 2026-07-30

### Added

- Cross-platform native Session Connector transport with independent,
  short-lived capabilities for Windows, macOS, and Linux
- Admin onboarding copy and workflow for a portable connector using an isolated
  installed-browser profile
- Public release documentation, synthetic product screenshots, and focused
  GitHub issue forms

### Security

- Native and browser-extension capabilities use different secrets and cannot be
  replayed across transport endpoints
- Native completion rejects browser origins, requires an explicit connector
  header, follows no CORS path, and preserves server-side credential validation
- Git history and release assets are scanned for secrets before publication

## 2.1.0 - 2026-07-30

### Added

- API-key expiry, exact IP/CIDR policies, safe grace-period rotation, and
  editable key policies
- P50/P95/error/account operational metrics, SQLite maintenance visibility, and
  metadata-only audit CSV export
- Exact admin-host restriction in addition to origin and CSRF controls
- Isolated SQLite restore drill, optional off-host rclone copy, coarse webhook
  alerts, and guarded Coolify release automation
- Dependency-free curl, Node.js, and Python client examples
- OpenAI compatibility smoke, explicitly gated load smoke, production-license
  audit, and full-history secret scanning

### Security

- Existing API-key values remain hash-only and raw replacement keys are shown
  once
- Spreadsheet formula injection is neutralized in audit CSV exports
- Legacy upstream false positives are allowlisted by exact Gitleaks fingerprint,
  not by broad path or commit exclusions
- Database migration and admin-host boundaries have dedicated regression tests
