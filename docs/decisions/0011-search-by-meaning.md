# 0011: Search by meaning and the library map

- Status: accepted
- Date: 2026-12-24

"The novel with a lighthouse and two sisters" finds nothing with a full-text index that wants every word. This record says
what turns a text into a vector, where vectors live, what may be read and shown, and how the map is drawn.

## Measured on

The descriptions of the 5,000 most downloaded Project Gutenberg books that have one (3,500 in English, 1,500 in French) with 48
half-remembered descriptions written for the test in both languages, many of them in another language than the book's
description; then 350 of these books imported in full. Quality is how many of the 48 books come first, in the first five and
in the first twenty. Times are from an Apple M5 Pro; "4 cores" is Ollama in a container limited to four of them without a GPU.

## Without a model

| Search | First | Five | Twenty |
| --- | --- | --- | --- |
| Every word (the existing search) | 0 | 0 | 0 |
| Any word, bm25, stop words dropped | 21 | 27 | 31 |
| Any word, the rarer the better (`Search::Words`) | 20 | 25 | 28 |

`Search::Words` is close to bm25 without a stop word list per language: a word that a fifth of the library has says nothing. It
reads the metadata only. It is what everyone gets, with no model and nothing to configure, and what search by meaning falls
back to when Ollama does not answer.

## The model

| Model | Size | First | Five | Twenty | Per text, 4 cores |
| --- | --- | --- | --- | --- | --- |
| `embeddinggemma:300m-qat-q8_0` | 338 MB | 37 | 46 | 46 | 0.18 s |
| `embeddinggemma` (16 bits) | 621 MB | 38 | 46 | 46 | 4.1 s |
| `bge-m3` | 1.2 GB | 33 | 41 | 44 | not measured |
| `qwen3-embedding:0.6b` | 639 MB | 32 | 40 | 46 | not measured |
| `granite-embedding:278m` | 562 MB | 16 | 28 | 36 | 0.51 s |
| `paraphrase-multilingual` | 562 MB | 15 | 29 | 38 | not measured |

The README recommends the first one. The admin pulls it, SnugRead does not distribute it. Its full 768 dimensions are kept: 512
lose two first places. The prompts its authors suggest changed nothing here, so none is sent and any model works.

**It runs in the admin's own Ollama** (`OLLAMA_EMBED_MODEL`), which SnugRead already uses. A model shipped in the image, or
downloaded by it, would add a native runtime and 100 MB at least to every install, including those that never use it. There
is no cloud option: search by meaning reads every book, which is another matter than one passage a reader asks about. It
is turned on with the reading assistant, the one switch that lets a model read books.

## Where vectors live

Vectors are signed bytes in an ordinary BLOB column (`meaning_vectors`), 768 bytes each: 15 MB for 10,000 books. Every one is
compared to the question, with no index.

| Reading and comparing | 20,000 × 256 | 60,000 × 256 | 60,000 × 768 |
| --- | --- | --- | --- |
| `sqlite-vec`, `vec0` table | 4 ms | 13 ms | 32 ms |
| `sqlite-vec`, function over a BLOB | 5 ms | 17 ms | 37 ms |
| libvips, one matrix product (chosen) | 13 ms | 33 ms | 108 ms |
| Plain Ruby | 104 ms | 386 ms | 884 ms |

`sqlite-vec` (MIT or Apache-2.0, active, still before 1.0) is faster, by a difference nobody feels next to the 50 ms the model
takes for the question. It was refused because its gem for ARM Linux is published as `arm64-linux`, which Bundler does not
install on `aarch64-linux`: the image would have to compile it. It would also load native code into every connection and put a
virtual table in `schema.rb`. libvips is in the image for the covers and multiplies matrices. An ordinary table is
dumped, backed up and replicated by Litestream like the others.

With 10,000 books and 60,000 passages the whole search takes 100 to 450 ms, 13 of them for the question.

## What is read, and what is shown

Each book has a vector for what it is about (title, authors, series, description, subjects) and one for its opening: the first
2,000 characters after the title page, and never more than 5% of the text.

Passages of about 1,200 characters are added **for the sections that somebody has read to the end**, and only those: text that nobody
has read is never sent to the model. A passage counts for a reader if `Books::ReadText` says they have read its
section. The others are left out before the ranking, so neither the results nor their order say anything about an unread page.

Highlights and notes, shared or not, are never read: only the metadata and the text of the book are.

A question always has closest books, even when it means nothing, and no score tells the difference. The page says "closest", not
"found", shows ten at most, and leaves out those far behind the first.

## In the background

`MeaningIndexJob` works for 20 seconds and queues itself again. It rests as long as it worked, runs one at a time after the
full-text index in the same worker, and is shown on the Activity page; the settings page says how many books are done and what
is wrong. A restart loses one batch. 5,000 books take about an hour on 4 cores, half of it rest; count several times that on a
small home server. When Ollama does not answer it is asked again ten minutes later.

`SearchIndexJob` deletes the vectors of a book whose text or metadata changed, and of a book that left. Vectors of another model
are ignored, then replaced.

Ollama starts one thread per core it sees. Limit it with `cpuset`, not with a CPU quota, which made a question take 13
seconds.

## The map

`LibraryMap` groups the books by what they are about (k-means, 4 to 16 groups, 2 seconds for 10,000 books) and arranges the groups
in rows of four by swapping them until no swap brings close ones nearer. On the test library 24 of the 26 closest pairs are
side by side. No library was needed, and a projection in two dimensions, tried first, left labels over each other and dots
without names.

- A group is named after the subjects a quarter of its books have, if they are twice as common there as elsewhere. Otherwise
  after the book in its middle: "Around “Madame Bovary”". A wrong name is worse than none.
- Places last. New books join the closest group. The map is drawn again when a quarter of the books came or left, from the groups and
  places there were.
- The map is the same for everyone and says nothing about who read what. Only the counts of books read are personal.
- Fewer than 24 books have no map.
