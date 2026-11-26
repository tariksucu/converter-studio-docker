# syntax=docker/dockerfile:1

# The Converter Studio command line (the npm package `converter-studio`, https://converter.studio)
# on Node.js 26 LTS and Alpine Linux. package.json pins the package's version, and
# package-lock.json its checksum; the image's version is the package's.

ARG NODE_IMAGE=node:26.13.1-alpine3.24

# npm installs the package on the build machine's own platform: it is plain JavaScript without
# dependencies, the same files on every platform. The final stage runs no command, so the arm64
# image builds without emulation.
FROM --platform=$BUILDPLATFORM ${NODE_IMAGE} AS install
WORKDIR /opt/converter-studio
COPY package.json package-lock.json ./
RUN npm ci --omit=dev --ignore-scripts --no-audit --no-fund --no-update-notifier \
    && mkdir /work

FROM ${NODE_IMAGE}

LABEL org.opencontainers.image.title="Converter Studio CLI" \
      org.opencontainers.image.description="A client for the hosted Converter Studio service: it uploads each file to converter.studio with your API key (network access needed) and downloads the result. HEIC, RAW, video, audio, PDF, Office documents and e-books." \
      org.opencontainers.image.url="https://converter.studio" \
      org.opencontainers.image.documentation="https://converter.studio/developers" \
      org.opencontainers.image.source="https://github.com/tariksucu/converter-studio-docker" \
      org.opencontainers.image.licenses="MIT" \
      org.opencontainers.image.vendor="Converter Studio"

ENV PATH=/opt/converter-studio/node_modules/.bin:$PATH
COPY --from=install /opt/converter-studio /opt/converter-studio
# The folder to mount files in, owned by the image's user for runs without --user. The user is
# the base image's `node`, given by number so that Kubernetes' runAsNonRoot can check it.
COPY --from=install --chown=1000:1000 /work /work
WORKDIR /work
USER 1000:1000

# `docker stop` sends SIGINT, which the command handles (it stops and exits with 130).
STOPSIGNAL SIGINT
ENTRYPOINT ["converter-studio"]
CMD ["--help"]
