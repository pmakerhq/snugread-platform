# Dropzone

A large drop target for uploading books into a managed library, with one UploadItem per file showing upload, analysis and its result.

## When to use

- The Upload page and the first import step of the setup wizard; the empty library state links here.
- Only for managed libraries. External folders are read from disk and never take uploads; show their path and a "Rescan" button instead.
- Not for a cover image on the edit metadata form (use a plain file field with a preview).

## ViewComponent

`Sr::DropzoneComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `library:` | `Library` (managed) | Target library, named in the help text. |
| `accept:` | default `.epub,.pdf,.cbz,.cbr,.mobi,.azw3` | Mirrors the server allow list. |
| `max_size:` | Integer bytes, default from `SNUGREAD_MAX_UPLOAD_SIZE` | Shown as "up to 500 MB each". |
| `disabled:` | `false`, `true` | Library not writable or disk full; sets `aria-disabled`. |

`Sr::UploadItemComponent`

| Param | Values | Notes |
| --- | --- | --- |
| `upload:` | `Import` record | File name, size, state. |
| `state:` | `:uploading`, `:analyzing`, `:done`, `:duplicate`, `:error` | Drives icon, meta line and end action. |
| `progress:` | 0 to 100 | Only for `:uploading`. |
| `message:` | String | Error or duplicate explanation. |

Slots: UploadItem `action` (optional) to override the end button ("Open", "Review", "Retry", cancel).

## Markup

```erb
<form action="<%= library_imports_path(library) %>" method="post" enctype="multipart/form-data"
      class="sr-dropzone" data-controller="dropzone"
      data-action="dragenter->dropzone#enter dragover->dropzone#over dragleave->dropzone#leave drop->dropzone#drop">
  <svg class="sr-icon" aria-hidden="true">...</svg>
  <p>Drop books here</p>
  <p class="sr-help">EPUB, PDF, CBZ, CBR, MOBI or AZW3, up to 500 MB each. They go to Novels.</p>
  <label class="sr-btn sr-btn--secondary">Choose files
    <input class="sr-sr-only" type="file" name="files[]" multiple accept=".epub,.pdf,.cbz,.cbr,.mobi,.azw3"
           data-action="dropzone#pick">
  </label>
</form>

<%= turbo_stream_from current_user, :imports %>
<ul id="uploads" aria-label="Uploads" aria-live="polite">
  <li class="sr-upload sr-upload--error">
    <svg class="sr-icon sr-upload__icon" aria-hidden="true">...</svg>
    <div><span class="sr-upload__name">Notre-Dame.epub</span>
         <span class="sr-upload__meta">This file isn't a valid EPUB. Re-export it or remove it.</span></div>
    <button class="sr-btn sr-btn--ghost" type="button">Retry</button>
  </li>
</ul>
```

## States

| State | What changes | Driven by |
| --- | --- | --- |
| Idle | Dashed `line-strong` border on `surface`, upload icon in `accent` | `.sr-dropzone` |
| Hover | The Choose files button gets `sunk`; the zone itself does not change | `.sr-btn--secondary:hover` |
| Focus | Ring on Choose files (the input is visually hidden, its label shows the ring through `:focus-within`, see report) | `:focus-visible` |
| Drag over | Border `accent`, background `accent-soft`, text "Release to upload 3 files" | `data-dragover="true"` |
| Disabled | `sunk` background, text `ink-subtle`, button disabled, help explains why | `aria-disabled="true"` |
| Uploading | File icon, "Uploading, 46% of 2.4 MB", thin progress bar, cancel button | UploadItem `:uploading`, `role="progressbar"` |
| Analyzing | Spinning loader icon in `accent`, "Analyzing metadata and cover" | UploadItem `:analyzing` |
| Done | Check icon in `success`, "Added to Novels", "Open" link | `.sr-upload--done` |
| Duplicate | Copy icon in `warning`, "Duplicate: same file as Les Misérables", "Review" link | `.sr-upload--duplicate` |
| Error | `danger` border on `danger-soft`, alert icon, message says what to do, "Retry" | `.sr-upload--error` |

## Stimulus and Turbo

- Book files never become Active Storage blobs (project rule), so no Active Storage direct upload. A small `dropzone` controller: `enter` and `leave` toggle `data-dragover` (state stays in the attribute), `drop` and `pick` post each file with `XMLHttpRequest` to `library_imports_path` and update that item's `aria-valuenow` and fill width from `upload.onprogress`. Cancel calls `xhr.abort()`.
- The server streams the file into the managed folder's incoming directory, validates type and size, computes the SHA-256, creates an `Import` and enqueues the Solid Queue analysis job.
- From then on the server owns the item: the job broadcasts `Turbo::StreamsChannel.broadcast_replace_to [user, :imports]` with `Sr::UploadItemComponent` for analyzing, done, duplicate or error. No polling.
- Without JavaScript the form still submits all files in one request; items appear when the page reloads.

## Accessibility

- The real control is a native `<input type="file" multiple>` inside its label; drag and drop is a shortcut, not the only way.
- The upload list is `aria-live="polite"`, so "Added to Novels" and errors are announced; an error item can use `role="alert"` once.
- Each status is icon + words. Progress is a `role="progressbar"` with a name ("Germinal.epub upload").
- Cancel and Retry buttons name the file.

## Don't

- Don't start uploading on dragenter; wait for the drop.
- Don't write vague errors ("Upload failed"); name the cause and the fix.
- Don't delete or skip duplicates silently; flag them and offer "Review".
- Don't hide finished items right away; keep the list until the user leaves the page.
