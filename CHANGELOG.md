# Changelog

All notable changes to this image are listed here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/). The image's version is the version of the
command inside it, the npm package `converter-studio`
([its changelog](https://github.com/tariksucu/converter-studio-js/blob/main/CHANGELOG.md)); a
version can be published again on a newer base image, and that is noted here.

## 1.0.0 - 2026-11-23

The first release.

- `converter-studio` 1.0.0 on Node.js 26.13.1 LTS and Alpine Linux 3.24, for `linux/amd64` and
  `linux/arm64`.
- Runs as uid 1000 (`node`), with `/work` as its working directory; works with any uid (`-u`), a
  read-only root filesystem and no capabilities.
- `docker stop` sends `SIGINT`, which the command handles (exit code 130).
- OCI labels for the title, description, website, documentation, source, licence and vendor.
