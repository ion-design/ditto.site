# API service (REST + MCP). Light — no browser needed (capture runs in the worker).
# Keep this digest identical in both stages (Node 22.23.5 / Debian Trixie).
FROM node:22-trixie-slim@sha256:f0960f8dc047f358e3fb428f36ccba21732194fa5f0cac849f401e63e62fb9e6 AS deps
WORKDIR /app

# Install production workspace deps from the lockfile.
COPY . .
# compiler/.harness is the verify build harness the worker installs at runtime.
# The API never builds clones (and has no npm), so its manifests stay out.
RUN npm ci --omit=dev && rm -rf compiler/.harness

FROM node:22-trixie-slim@sha256:f0960f8dc047f358e3fb428f36ccba21732194fa5f0cac849f401e63e62fb9e6
WORKDIR /app

# The API never installs packages or compiles native addons at runtime, so the
# package managers and the Node/OpenSSL development headers stay out of the image.
RUN apt-get update && apt-get upgrade -y \
    && apt-get install -y --no-install-recommends ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    && rm -rf /usr/local/lib/node_modules /usr/local/include/node /opt/yarn-v* \
       /usr/local/bin/npm /usr/local/bin/npx /usr/local/bin/corepack \
       /usr/local/bin/yarn /usr/local/bin/yarnpkg

# Public AWS RDS trust bundle, checksum-pinned.
ADD --chmod=644 --checksum=sha256:90a6f1a7978a1b1b096dca6c57511ca48d3b8cf052f8e704baf358f34ea2f21b https://truststore.pki.rds.amazonaws.com/global/global-bundle.pem /opt/aws/rds-ca.pem
ENV NODE_EXTRA_CA_CERTS=/opt/aws/rds-ca.pem

COPY --from=deps /app /app
# The earlier AWS images kept the bundle at /app/rds-ca.pem; deployments that
# still set NODE_EXTRA_CA_CERTS to that path keep working.
RUN ln -s /opt/aws/rds-ca.pem /app/rds-ca.pem

ENV PORT=8787
EXPOSE 8787

# Same process `npm run start --workspace @cloner/api` launched (tsx src/server.ts
# from packages/api), without npm in between.
WORKDIR /app/packages/api
CMD ["node", "/app/node_modules/tsx/dist/cli.mjs", "src/server.ts"]
