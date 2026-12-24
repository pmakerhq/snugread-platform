# 0012: Matching an audiobook to its book

- Status: accepted
- Date: 2026-12-24

An audiobook and its book are one place, reached by reading or by listening. This record says how a moment of the audio is
matched to a place in the text, and what is kept.

## Files

An audiobook is an M4B file, or a folder with MP3 files, found by the library scan. It is a file of the library like a book:
read where it is, never written, renamed, moved or copied into Active Storage. `audiobooks` keeps what ffprobe says about it
(tracks, durations, chapters) and the book an admin attached it to. The row survives a move or a rename (same sizes and dates), and
a folder that is not mounted.

## One measure of place

A place is a share of the book: `start_fraction` of its section, plus the share of the **letters** of that section before it, times
the length of the section. Letters are the text without white space and soft hyphens, the only count that is the same in the
file, on the server (`Extractors.letters`) and on the page (`letters.js`). Clients get times and shares, and need no
identifiers inside the text.

## Three ways to know where the audio is

1. **Media Overlays.** The EPUB says which element each piece of audio reads. Exact, nothing to compute. The reading engine has a
   player for them, but one that steps through elements: no time, no 15 seconds back, no chapters, and it marks the wrong
   page of a fixed layout. SnugRead reads the SMIL files itself and plays them like any audiobook.
2. **Chapters** (`Audiobooks::ChapterMatch`), as soon as an audiobook is attached. Chapters pair up in order by title and
   number, else by how far they are. Between two pairs the place moves with the time. It is an estimate, and the
   player says so.
3. **Sentences** (`Audiobooks::SentenceMatch`), with a transcription server. Five minutes of audio at a time are transcribed, and runs of
   three words that appear once in the book and once in the piece tie the two together. Misheard names and numbers do not
   matter, and neither do wrong chapters: the whole book is searched. Known sentences are marked on the page; more than 30
   seconds away from one, the place is an estimate again.

Measured on 20 minutes of a novel read by a synthetic voice, with the smallest useful English model: all 220 sentences
found, half of them within 0.2 s and all within 1 s. With the chapters alone, the place was off by 84 characters for
half of the sentences, and by up to three pages where the recording stopped inside a chapter.

## The transcription server

Any server that answers `POST /v1/audio/transcriptions` with the times of its segments (`verbose_json`). Transcribing in the image
was the alternative: a model of 150 MB to 3 GB and a processor busy for hours, for a feature that works without it.

- The audio leaves the server only when `SNUGREAD_TRANSCRIBE_URL` is set, an admin allowed **that host** in Settings, and an
  admin started the matching of that book. Another host asks again.
- It gets audio without tags under the name `audio.m4a` or `audio.mp3`, and the language. Never the title, the file name or the text.
- What it heard is not kept, only the time of each sentence.

## The job

`AudiobookAlignmentJob` does one piece, saves, and queues itself again: a restart loses five minutes of audio at most. One runs at a
time, below every import. It can be stopped and goes on from there. A server that does not answer is asked again after 1, 5 and
15 minutes. The time it takes is announced before the start, and corrected with the speed measured.

Alignments are disposable. `SearchIndexJob` drops them when the text of the book changes, and works out the chapters again.

## Reading position

There is one, the Readium locator of the page. While an audiobook is open the exact time goes with it, in `locations.fragments`
as `t=81.5` (Media Fragments). Clients that do not know audiobooks read the same locator as before, and the
time is used only if it still falls on that page.

## Left out

Uploading audio from the browser, audiobooks made of several M4B files, MP3 files at the root of a library, PDF and comics
(no flowing text), and audio kept on the device.
