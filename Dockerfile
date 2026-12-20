FROM node:24-bookworm-slim AS build
WORKDIR /app
ENV NEXT_TELEMETRY_DISABLED=1
COPY package.json yarn.lock ./
RUN yarn install --frozen-lockfile --non-interactive --ignore-scripts --network-timeout 120000 --network-concurrency 8 && yarn cache clean
COPY . .
# Preserve the existing public configuration names.
ARG NEXT_PUBLIC_HubUrl
ARG NEXT_PUBLIC_URL
RUN NODE_OPTIONS=--max-old-space-size=2048 RAYON_NUM_THREADS=2 yarn build
# Standalone uses the compiled config.
RUN rm -rf .next/standalone/node_modules/typescript

FROM debian:bookworm-slim AS runtime
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates libstdc++6 libatomic1 \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /app
ENV NODE_ENV=production NEXT_TELEMETRY_DISABLED=1 HOSTNAME=0.0.0.0 PORT=3000
COPY --from=build /usr/local/bin/node /usr/local/bin/node
COPY --from=build /app/.next/standalone ./
COPY --from=build /app/.next/static ./.next/static
COPY --from=build /app/public ./public
RUN mkdir -p .next/cache && chown -R 1000:1000 .next/cache .next/server
USER 1000:1000
EXPOSE 3000
HEALTHCHECK --interval=30s --timeout=5s --start-period=30s --retries=3 \
  CMD ["node", "-e", "fetch('http://127.0.0.1:'+process.env.PORT+'/api/health').then(r=>process.exit(r.status===204?0:1)).catch(()=>process.exit(1))"]
CMD ["node", "server.js"]
