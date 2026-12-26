# Dropzone

A large drop target for uploading books into a managed library, with one UploadItem per file showing upload and its result.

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
| `name:`, `size:` | String, Integer bytes | File name and size as sent by the browser. |
| `state:` | `:uploading`, `:done`, `:duplicate`, `:error` | Drives icon, meta line and end action. |
| `progress:` | 0 to 100 | Only for `:uploading`. |
| `message:` | String | Error or duplicate explanation. |
| `href:` | String | Book page of a done or duplicate file: an "Open the book" link under the meta line. |

No slots: V1 items have no end action (no cancel, retry or review).

## Markup

```erb
<form action="<%= library_uploads_path(library) %>" method="post" enctype="multipart/form-data"
      class="sr-dropzone" data-controller="upload"
      data-action="dragenter->upload#enter dragover->upload#over dragleave->upload#leave drop->upload#drop">
  <svg class="sr-icon" aria-hidden="true">...</svg>
  <p>Drop books here</p>
  <p class="sr-help">EPUB, PDF, CBZ, CBR, MOBI or AZW3, up to 500 MB each. They go to Novels.</p>
  <label class="sr-btn sr-btn--secondary">Choose files
    <input class="sr-sr-only" type="file" name="files[]" multiple accept=".epub,.pdf,.cbz,.cbr,.mobi,.azw3"
           data-action="upload#pick">
  </label>
</form>

<ul id="uploads" aria-label="Uploads" aria-live="polite">
  <li class="sr-upload sr-upload--error">
    <svg class="sr-icon sr-upload__icon" aria-hidden="true">...</svg>
    <div><span class="sr-upload__name">Notre-Dame.epub</span>
         <span class="sr-upload__meta">This file isn't a valid EPUB. Re-export it or remove it.</span></div>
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
| Uploading | File icon, "Uploading, 46% of 2.4 MB", thin progress bar | UploadItem `:uploading`, `role="progressbar"` |
| Done | Check icon in `success`, "Added" | `.sr-upload--done` |
| Duplicate | Copy icon in `warning`, "Already in Novels: Les Misérables" | `.sr-upload--duplicate` |
| Error | `danger` border on `danger-soft`, alert icon, message says what to do | `.sr-upload--error` |

## Stimulus and Turbo

- Book files never become Active Storage blobs (project rule), so no Active Storage direct upload. The form is a plain multipart form posting `files[]` to `library_uploads_path` (`UploadsController#create`), which validates content type and size and writes the file into the managed library folder (`BookUpload`).
- The `upload` controller: `enter` and `leave` toggle `data-dragover` (state stays in the attribute); `drop` and `pick` send each file in 8 MB chunks with `tus-js-client` to `ResumableUpload` (four files at a time, automatic resume), and move that item's `aria-valuenow` and fill width from `onProgress`. A final JSON request to `UploadsController#create` adds the file to the library. Its answer (`created`, `duplicate`, `invalid`) sets the final state; its `book_id` reveals the item's hidden "Open the book" link. Items are cloned from a `<template>` holding `Sr::UploadItemComponent` with all state icons.
- `beforeunload` warns while uploads are running. No cancel button and no Turbo Stream: analysis runs in the background and its result shows on the library, not on this page.
- Without JavaScript the form submits all files in one request and the server renders the same items (`Sr::UploadItemComponent`) as a results page.

## Accessibility

- The real control is a native `<input type="file" multiple>` inside its label; drag and drop is a shortcut, not the only way.
- The upload list is `aria-live="polite"`, so "Added to Novels" and errors are announced; an error item can use `role="alert"` once.
- Each status is icon + words. Progress is a `role="progressbar"` with a name ("Germinal.epub upload").
- Each item names its file in the progress label.

## Don't

- Don't start uploading on dragenter; wait for the drop.
- Don't write vague errors ("Upload failed"); name the cause and the fix.
- Don't delete or skip duplicates silently; flag them and name the existing book.
- Don't hide finished items right away; keep the list until the user leaves the page.
