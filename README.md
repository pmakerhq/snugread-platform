# SnugRead

[![CI](https://github.com/pmakerhq/snugread-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/pmakerhq/snugread-platform/actions/workflows/ci.yml)
[![Docker](https://github.com/pmakerhq/snugread-platform/actions/workflows/docker.yml/badge.svg)](https://github.com/pmakerhq/snugread-platform/pkgs/container/snugread-platform)
[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-blue.svg)](LICENSE)

A simple, self-hosted e-book library. Your whole library, available and synced on
every device, reading progress included.

> Early stage: the platform skeleton is in place, features are not implemented yet.

## Run with Docker

```sh
curl -O https://raw.githubusercontent.com/pmakerhq/snugread-platform/main/docker-compose.yml
docker compose up -d
```

SnugRead is then available on http://localhost:3000.

Images are published to GitHub Container Registry for `linux/amd64` and `linux/arm64`:

| Tag | Content |
| --- | --- |
| `latest` | Latest release |
| `X.Y.Z`, `X.Y` | A specific release |
| `edge` | Latest commit on `main` |

All data (SQLite databases and uploaded files) lives in a single volume mounted at
`/rails/storage`. Database migrations run automatically on every start.

## Configuration

Everything is configured through environment variables.

| Variable | Required | Description |
| --- | --- | --- |
| `SECRET_KEY_BASE` | No | Generated and stored in the volume on first boot if not set. Generate one with `openssl rand -hex 64`. |
| `MISSION_CONTROL_USER` / `MISSION_CONTROL_PASSWORD` | No | HTTP basic auth for the background jobs dashboard at `/jobs`. Access is denied unless both are set. |
| `LITESTREAM_REPLICA_BUCKET` | No | Enables continuous SQLite backups to this S3 bucket. |
| `LITESTREAM_ACCESS_KEY_ID` / `LITESTREAM_SECRET_ACCESS_KEY` | With Litestream | Credentials for the backup bucket. |
| `SNUGREAD_BACKUP_PATH` | No | Backup root for database snapshots and original files (default `/rails/storage/backups`). |
| `SNUGREAD_DB_BACKUP_KEEP` | No | Number of daily database snapshots to keep (default `14`). |
| `SNUGREAD_LIBRARY_ROOT` | No | Folder holding managed libraries (default `/rails/storage/library`). |
| `SNUGREAD_EXTERNAL_ROOTS` | No | Colon-separated folders external libraries may live in (default `/books`). |
| `SNUGREAD_MAX_UPLOAD_SIZE` | No | Largest book file accepted by the web upload, in bytes (default `524288000`, 500 MB). If you set Thruster's `MAX_REQUEST_BODY`, keep it at least as large. |
| `SNUGREAD_AUTO_ENRICH` | No | Set to `true` to complete missing metadata (description, cover, publisher...) automatically after each import, from [Open Library](https://openlibrary.org) and [Google Books](https://books.google.com). Default `false`: nothing leaves your server unless an admin clicks "Find missing metadata" on a book page. Either way the title, author and ISBN of the book are sent to these two services. |
| `GOOGLE_BOOKS_API_KEY` | No | Optional Google Books API key, for a higher request quota. |
| `SNUGREAD_WATCH` | No | Set to `false` to disable the folder watcher (default: enabled). |
| `SNUGREAD_WATCH_POLLING` | No | Set to `true` to watch libraries by polling instead of filesystem events (network mounts). |
| `SNUGREAD_PORT` | No | Host port used by `docker-compose.yml` (default `3000`). |

### Email

Email is optional. Without `SMTP_ADDRESS`, the sign-in link, "Forgot your password?" and
"Email the invitation" are hidden (invitation links stay copy-only).

| Variable | Required | Description |
| --- | --- | --- |
| `SMTP_ADDRESS` | To enable email | SMTP server host. |
| `SMTP_PORT` | No | Default `587`. |
| `SMTP_USERNAME` / `SMTP_PASSWORD` | Usually | SMTP credentials. |
| `SMTP_AUTHENTICATION` | No | `plain` (default), `login` or `cram_md5`. |
| `SMTP_ENABLE_STARTTLS` | No | Default `true`. |
| `MAILER_FROM` | Recommended | Sender, e.g. `SnugRead <noreply@books.example.com>`. |
| `SNUGREAD_HOST` | With SMTP | Public host used in email links, e.g. `books.example.com`. The app refuses to boot without it when `SMTP_ADDRESS` is set. |
| `SNUGREAD_PROTOCOL` | No | Default `https`. |

Sample for a transactional relay:

```yaml
SMTP_ADDRESS: smtp.example.com
SMTP_USERNAME: apikey
SMTP_PASSWORD: change-me
MAILER_FROM: SnugRead <noreply@books.example.com>
SNUGREAD_HOST: books.example.com
```

SnugRead is an installable PWA. Browsers only register the service worker and offer
"Install" over HTTPS (or on `localhost`), so put the container behind a TLS reverse proxy.

See [docs/backups.md](docs/backups.md) for backups and restores.

## Libraries

A library is a named set of books bound to one folder. Admins manage them under **Libraries**.

- **Managed**: SnugRead creates the folder in `SNUGREAD_LIBRARY_ROOT` and receives uploads there.
- **External**: an existing folder, such as a NAS share, mounted into the container. It must be inside
  one of the `SNUGREAD_EXTERNAL_ROOTS` and is read-only unless an admin enables writing.

Mount the folder in `docker-compose.yml` (a commented example is included):

```yaml
volumes:
  - /srv/books:/books:ro
```

Keep `:ro` unless you want SnugRead to rename, move or rewrite files: it makes the folder read-only
at the mount level, so nothing can be changed even by mistake. To allow writing, drop `:ro`, make the
folder writable by the container user (set `user: "UID:GID"` on the service, or `chown`/`chmod` the
folder), then enable writing on the library. Originals are backed up before any change.

A library folder cannot be inside the backup root, `storage/images` or `storage/cache`, and two
libraries cannot overlap. Removing a library never deletes files.

### Folder watching

SnugRead watches library folders: files added, changed, moved or deleted are picked up within seconds
(after a 5 second debounce) with no manual import. The watcher runs inside the web process, one per
container. As a safety net, every library is also rescanned every hour, and admins can click
**Rescan** on a library at any time. The library page refreshes by itself when a scan finishes.

- Filesystem events do not cross network mounts (NFS, SMB) or Docker Desktop bind mounts. Set
  `SNUGREAD_WATCH_POLLING=true` to poll instead, or rely on the hourly rescan.
- On Linux, a large library can exceed the inotify limit. The watcher then logs an error and stops,
  and the hourly rescan takes over. Raise the limit on the host, for example
  `sudo sysctl fs.inotify.max_user_watches=524288`.
- `SNUGREAD_WATCH=false` turns the watcher off; the hourly rescan and the Rescan button still work.

## Development

Requirements: Ruby (see `.ruby-version`), Node.js (see `.node-version`), Yarn.

```sh
bin/setup      # install dependencies, prepare the database, start the server
bin/dev        # start the app with CSS/JS watchers
bin/rspec      # run the test suite
bin/ci         # run the full CI locally (lint, security, tests)
```

API documentation is generated from the specs with rswag and served at `/api-docs`.

## Contributing

Contributions are welcome! Read [CONTRIBUTING.md](CONTRIBUTING.md) and the
[Code of Conduct](CODE_OF_CONDUCT.md) before opening an issue or a pull request.

## Security

See [SECURITY.md](SECURITY.md) to report a vulnerability.

## License

[AGPL-3.0](LICENSE)
