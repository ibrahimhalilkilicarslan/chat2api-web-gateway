import { execFileSync } from 'node:child_process'
import { readFileSync, realpathSync, statSync, writeFileSync } from 'node:fs'
import { parseEnv } from 'node:util'

// Coolify can run Compose inside a disposable checkout. Its API retains the
// generated manifest. Reuse the protected environment from the prior capture
// and refresh only the platform metadata that can change on each deployment.
const [container, project, reference, manifestPath, environmentPath] = process.argv.slice(2)
const metadataNames = ['COOLIFY_CONTAINER_NAME', 'SOURCE_COMMIT']

async function capture() {
  const origin = new URL(process.env.COOLIFY_URL)
  if ((!['https:', 'http:'].includes(origin.protocol))
    || (origin.protocol === 'http:' && !['127.0.0.1', 'localhost'].includes(origin.hostname))
    || origin.username || origin.password || origin.search || origin.hash || origin.pathname !== '/') {
    throw new Error('Invalid Coolify origin')
  }
  if (!process.env.COOLIFY_TOKEN || !/^[a-zA-Z0-9_-]+$/.test(project) || project !== process.env.COOLIFY_RESOURCE_UUID) {
    throw new Error('Invalid resource')
  }
  const file = realpathSync(reference)
  const stat = statSync(file)
  if (!stat.isFile() || stat.uid !== process.getuid() || (stat.mode & 0o777) !== 0o600) {
    throw new Error('Invalid reference environment')
  }
  const response = await fetch(new URL(`/api/v1/applications/${project}`, origin), {
    headers: { authorization: `Bearer ${process.env.COOLIFY_TOKEN}` },
    redirect: 'error',
    signal: AbortSignal.timeout(20_000),
  })
  if (!response.ok) throw new Error('Resource unavailable')
  const app = await response.json()
  if (app.uuid !== project || app.build_pack !== 'dockercompose' || !app.docker_compose) {
    throw new Error('Generated Compose is missing')
  }

  let environment = readFileSync(file, 'utf8')
  const previous = parseEnv(environment)
  for (const name of metadataNames) {
    const format = `{{range .Config.Env}}{{if eq (index (split . "=") 0) "${name}"}}{{println .}}{{end}}{{end}}`
    const line = execFileSync('docker', ['inspect', '--format', format, container], { encoding: 'utf8' }).trim()
    if (!line || line === `${name}=${previous[name]}`) continue
    const value = line.slice(name.length + 1)
    if (!line.startsWith(`${name}=`) || !/^[a-zA-Z0-9_.-]+$/.test(value)) throw new Error('Invalid release metadata')
    const assignment = new RegExp(`^(?:export[ \\t]+)?${name}[ \\t]*=[^\\r\\n]*$`, 'm')
    environment = assignment.test(environment)
      ? environment.replace(assignment, line)
      : `${environment.trimEnd()}\n${line}\n`
  }
  writeFileSync(manifestPath, app.docker_compose, { flag: 'wx', mode: 0o400 })
  writeFileSync(environmentPath, environment, { mode: 0o600 })
}

try {
  await capture()
} catch {
  process.stderr.write('Cannot capture the generated Gateway manifest and its private environment.\n')
  process.exitCode = 1
}
