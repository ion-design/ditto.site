# Runtime image maintenance

Build both services from the reviewed source revision. A certificate-only overlay
over an older application image does not update its application or operating-system
packages.

```sh
docker build --platform linux/amd64 -f docker/api.Dockerfile -t ditto-api:candidate .
docker build --platform linux/amd64 -f docker/worker.Dockerfile -t ditto-worker:candidate .
```

Both images use the same digest-pinned Node 22 / Debian Trixie base, apply available
OS updates, and provide the public AWS RDS trust bundle at `/opt/aws/rds-ca.pem`
(also linked at `/app/rds-ca.pem`, the path earlier AWS images used). The bundle is
checksum-pinned; revalidate the checksum when updating it. Application secrets are
supplied by the deployment, never copied into the image. Yarn, Corepack and the
Node/OpenSSL development headers are removed from both images.

`tsx` is a runtime dependency because both services execute TypeScript. Development
packages are omitted from the images.

The API image has no npm. It starts `tsx src/server.ts` from `packages/api`, the
process `npm run start --workspace @cloner/api` used to launch, and it does not ship
`compiler/.harness`. Run migrations from it without npm:

```sh
cd /app/packages/db && node /app/node_modules/tsx/dist/cli.mjs src/migrate.ts
```

The worker keeps npm (updated to refresh its bundled dependencies) because verify
provisions the build harness with `npm install`. It installs Chromium and its
required system packages using the lockfile's Playwright version, without the
unused Firefox and WebKit stacks, and removes Xvfb because every launch is
headless. Keep the Playwright package and browser installation together. The
existing `tini` process reaper and per-worker harness paths remain in place.

The generated Next.js applications and both harness manifests use the patched
Next 15 maintenance release. The PostCSS override also applies to generated
applications so they do not reinstall Next's older pinned transitive version.

Before promoting a new digest, run type checking, the existing browser/API/worker
tests, image vulnerability scans, and a local Chromium launch/fixture capture.
Verify the API health endpoint and credential denial behavior in an isolated
environment. Deployment still requires the established workload handoff and an
RDS TLS/application check; a local image scan does not clear the running-image
findings or establish compatibility with an unknown historical source revision.

References: [Playwright custom containers](https://playwright.dev/docs/docker),
[AWS RDS trust bundle](https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem).
