# Backups

SnugRead keeps two safety nets. Only precious data is backed up: the primary database and
the original book files. Images (`storage/images/`) and caches (`storage/cache/`) are
disposable, regenerable from the books, and never backed up.

Back up the whole `/rails/storage` volume as well: it holds the database, the images and the
backups below.

## Where

Backups live in the backup root: `SNUGREAD_BACKUP_PATH`, default `/rails/storage/backups`
(`storage/backups` in development). Directories are `0700`, files `0600`. Library folders
must never be placed inside it.

```
backups/
  db/snugread-production-20261219T030000Z.sqlite3
  files/2026/12/20261219T101500Z-write_back-3fa91c2e/book.epub
```

## Database snapshots

`DatabaseBackupJob` runs every day at 3am (`config/recurring.yml`). It writes a consistent
online copy of the primary database (`VACUUM INTO`), checks it with `PRAGMA integrity_check`
and deletes it, raising an error, if the check fails. The newest `SNUGREAD_DB_BACKUP_KEEP`
snapshots are kept (default `14`, never fewer than one). Older ones are removed only after a
successful backup.

Run it on demand:

```sh
bin/rails snugread:backup:db
```

### Restore the database

1. Stop the container.
2. Copy the chosen snapshot over `storage/production.sqlite3`.
3. Delete `storage/production.sqlite3-wal` and `storage/production.sqlite3-shm`.
4. Start the container.

The snapshot also holds the identifier that native clients use to recognize the server at several
addresses (`identifier` in `GET /api/v1/server`), so a restored server keeps it. Two exceptions:

- A snapshot older than this feature has none: the server gets a new one when it starts.
- A copy that runs next to the original, such as a test server, has the same one. Give the copy its own:

  ```sh
  bin/rails runner 'Setting.instance.update!(server_identifier: SecureRandom.uuid)'
  ```

## Original files

SnugRead copies a file to `files/` before changing its content (metadata write-back, EPUB
repair) and aborts the change if the copy fails. Moving or renaming a file creates no backup.
Deleting a book moves its file into the same area: that is the trash (Admin, Trash). The book
row stays, so restoring it from the trash brings back its reading progress, bookmarks and
notes; it goes back to its original path, or to its layout path with a " (n)" suffix when
that one is taken. Trash entries older than `SNUGREAD_TRASH_DAYS` days (default `30`) are
deleted for good every day at 4:30am, along with the book row.

```sh
bin/rails "snugread:backup:list_files[20]"     # id, date, reason, original path
bin/rails "snugread:backup:restore_file[ID]"   # restore by id
```

Restoring copies the file back to its original path. If a file is already there, the copy is
written next to it as `name (restored).ext`; nothing is ever overwritten.

## Litestream (optional)

For continuous replication of the SQLite databases, set `LITESTREAM_REPLICA_BUCKET`,
`LITESTREAM_ACCESS_KEY_ID` and `LITESTREAM_SECRET_ACCESS_KEY`. Nothing else depends on it.
