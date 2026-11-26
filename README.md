# Converter Studio File Converter for Docker

The official Docker image of the [Converter Studio](https://converter.studio) command line, a
**client for the hosted converter.studio service**. The conversions run on Converter Studio's
servers, not in the container, so the container needs **network access** and a Converter Studio
**API key**: each file is **uploaded** to converter.studio, converted there, and the result is
downloaded next to it. Every conversion uses your account's credits, the same as on the website;
see [pricing](https://converter.studio/pricing).

To convert on your own computer, without uploading anything and without a network, use
[Converter Studio for desktop](https://converter.studio/download) instead: the app converts
locally, and so does the `converter-studio` command it installs.

With this image you can convert iPhone photos (HEIC), camera RAW photos, videos, audio,
documents, spreadsheets, presentations, e-books, subtitles, fonts, data files and archives (67
formats) from a terminal, a script, a CI job or a server, with nothing to install but Docker or
Podman. The image is small because it holds only the command and Node.js: no FFmpeg, ImageMagick
or LibreOffice.

```console
$ export CONVERTER_STUDIO_API_KEY=cvs_live_...
$ docker run --rm -e CONVERTER_STUDIO_API_KEY -v "$PWD:/work" -u "$(id -u):$(id -g)" \
    converterstudio/file-converter convert IMG_1234.HEIC --to jpg
[1/1] IMG_1234.HEIC -> jpg
  saved IMG_1234.jpg (11.1 KB, 1 credit)
IMG_1234.jpg
```

## Quick reference

| What          | Value                                                                                                                                               |
| ------------- | --------------------------------------------------------------------------------------------------------------------------------------------------- |
| Image         | `converterstudio/file-converter` (Docker Hub), `ghcr.io/tariksucu/converter-studio` (GitHub)                                                        |
| Tags          | `1.0.0`, `1.0`, `1`, `latest`: the version of the command inside                                                                                    |
| Platforms     | `linux/amd64`, `linux/arm64` (Apple silicon Macs, AWS Graviton, 64-bit Raspberry Pi OS)                                                             |
| Inside        | the command `converter-studio` (the npm package [converter-studio](https://www.npmjs.com/package/converter-studio)) on Node.js 26 LTS, Alpine Linux |
| User          | uid 1000 (`node`), not root; working directory `/work`                                                                                              |
| API reference | <https://converter.studio/developers>                                                                                                               |
| Source        | <https://github.com/tariksucu/converter-studio-docker>                                                                                              |

## API key

Create a key on your [account page](https://converter.studio/account#api-keys) (keys start with
`cvs_live_`). Free accounts get credits every day, Pro and Premium their monthly credits. Most
files cost 1 credit; audio and video are priced by their length.

Keep the key out of your command lines:

- `-e CONVERTER_STUDIO_API_KEY` (a name without `=value`) copies the variable from your shell, so
  the key is not in the command or your shell history;
- `--env-file converter-studio.env`, a file with the line `CONVERTER_STUDIO_API_KEY=cvs_live_...`;
- a mounted file read with `--api-key-file`, such as a Docker or Compose secret (below).

The command never prints the key, and the image holds none.

## Converting files

The container's working directory is `/work`: mount the folder with your files there. Results are
written to the same folder, or to `--output-dir` (a path inside it), and an existing file is never
replaced unless you pass `--overwrite` (the result gets `-1`, `-2`... instead).

Pass `-u "$(id -u):$(id -g)"` so the results belong to you. Without it the container runs as uid
1000, which can only write to a folder that uid 1000 may write to; otherwise the result cannot be
saved (`EACCES: permission denied`) after the conversion has run. On Docker Desktop for Mac and
Windows any mounted folder is writable, so `-u` is not needed there; with rootless Podman use
`--userns=keep-id` instead.

```console
$ alias converter-studio='docker run --rm -e CONVERTER_STUDIO_API_KEY -v "$PWD:/work" -u "$(id -u):$(id -g)" converterstudio/file-converter'

$ converter-studio convert talk.mov --to mp4 -O height=720 -O quality=balanced --output-dir out
[1/1] talk.mov -> mp4
  saved out/talk.mp4 (18.8 KB, 1 credit)
out/talk.mp4

$ converter-studio convert *.heic --to jpg --output-dir jpg -O keepMetadata=true
$ converter-studio convert scan.pdf --to docx -O ocr=true
$ converter-studio convert https://example.com/report.docx --to pdf
$ converter-studio formats --from heic
$ converter-studio account
```

Files are named relative to the mounted folder (`photos/IMG_1234.HEIC`, not an absolute path on
your computer). A link (`https://...`) is fetched by Converter Studio itself and never passes
through your machine.

In Windows PowerShell (Docker Desktop):

```powershell
$env:CONVERTER_STUDIO_API_KEY = 'cvs_live_...'
docker run --rm -e CONVERTER_STUDIO_API_KEY -v "${PWD}:/work" converterstudio/file-converter convert photo.heic --to jpg
```

### Options

| Option                                  | What it does                                                                   |
| --------------------------------------- | ------------------------------------------------------------------------------ |
| `-t`, `--to FORMAT`                     | the target format (`jpg`, `mp4`, `pdf`...)                                     |
| `-o`, `--output-dir DIR`                | where results go (default: the current folder, `/work`)                        |
| `-O`, `--option KEY=VALUE`              | a conversion setting, repeated for more; `KEY:=JSON` sends a JSON value        |
| `--max-credits N`                       | the most a conversion may cost to start on its own (default 20)                |
| `--timeout SECONDS`                     | how long to wait for each conversion (default 600)                             |
| `--overwrite`                           | replace existing files (otherwise the result gets `-1`, `-2`...)               |
| `--json`                                | print one JSON object per file (or the formats, or the account) to stdout      |
| `-q`, `--quiet`                         | print only errors                                                              |
| `--api-key-file PATH`, `--base-url URL` | the key from a file instead of `CONVERTER_STUDIO_API_KEY`; another API address |

The conversion settings (`quality`, `height`, `maxKb`, `pageRange`, `ocr`, `compression`...) and
which conversions they apply to are listed on the [API page](https://converter.studio/developers).
`docker run --rm converterstudio/file-converter --help` shows the command's own help.

Progress goes to stderr and the saved paths to stdout, one per line. Exit codes: `0` all done,
`1` a conversion or request failed, `2` wrong usage, `3` no API key or a key that does not work,
`4` not enough credits or a price over `--max-credits`, `5` a conversion did not finish within
`--timeout`, `130` interrupted (Ctrl-C or `docker stop`).

### Docker Compose, with the key as a secret

```yaml
services:
  convert:
    image: converterstudio/file-converter:1
    user: '1000:1000' # your uid and gid (id -u, id -g)
    volumes:
      - ./files:/work
    secrets:
      - converter_studio_key
    command:
      - convert
      - scan.pdf
      - --to
      - docx
      - --option
      - ocr=true
      - --api-key-file
      - /run/secrets/converter_studio_key

secrets:
  converter_studio_key:
    file: ./converter-studio-key.txt
```

`docker compose run --rm convert` converts `files/scan.pdf` to `files/scan.docx`.

## Security

- Runs as uid 1000 (`node`), given by number so that Kubernetes' `runAsNonRoot` can check it; any
  other uid works with `-u`.
- Runs with `--read-only`, `--cap-drop ALL` and `--security-opt no-new-privileges`.
- `docker stop` and Ctrl-C stop the command at once (the image's stop signal is `SIGINT`).
- The command is the npm package `converter-studio` at a fixed version, checked against its
  checksum when the image is built. Release images are built by GitHub Actions in the public
  repository, with provenance and an SBOM attached.

## Limits

- The largest file depends on the plan (`converter-studio account` shows it). Large files are
  uploaded in parts on their own.
- Audio and video length also depends on the plan.
- Results are kept for 6 hours on Converter Studio's servers, then deleted.
- One file in, one file out: no merging or splitting of PDFs.

## Privacy

Your files are sent to Converter Studio (converter.studio) to be converted. Uploaded files are
deleted as soon as they are converted, and results 6 hours later. Each request also says which
client sent it (`X-Converter-Studio-Client: node/<version>`, the command inside the image), for
usage statistics only. See the [privacy policy](https://converter.studio/privacy) and the
[terms](https://converter.studio/terms).

## Links

- Converter Studio: <https://converter.studio>
- API documentation: <https://converter.studio/developers>
- Pricing: <https://converter.studio/pricing>
- The command (JavaScript and TypeScript client and CLI):
  <https://github.com/tariksucu/converter-studio-js>
- This image's source, issues and changelog: <https://github.com/tariksucu/converter-studio-docker>
- Support: <support@converter.studio>

MIT licensed. © Converter Studio.
