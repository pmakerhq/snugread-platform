# 0008: Story so far and characters

- Status: accepted
- Date: 2026-12-24

Both features quote and sum up what a reader has read. The rule they are built around: nothing from beyond the position is
shown, stored for that reader or sent to a model.

## Text

All of it comes from `Books::ReadText`, read again for each request and each step of a job. `ReadText.earlier_volumes` gives
the volumes of the series before this one: lower number, status "read", not started again since. Highlights are shown only
when `ReadText#passed?` finds them in the text read. `ReadText#prose` leaves out
printed tables of contents, which name the chapters to come, and the notice and license around Project Gutenberg books.

## Recaps

`Books::RecapPlan` cuts the text read into steps of about 10,000 characters that end with a sentence, chapter by chapter.
Short sections join the next one. For each step the model gets the story so far, its notes on the chapter and the passage,
and gives both back. A step with its instructions and answer fits in a context of 8,192 tokens, which small local models have.

A recap is stored under a digest of **all the text up to the end of its step** (`recaps.digest`, each digest includes the one
before). It follows that:

- someone finds a recap only by having read exactly that text, whoever asked for it;
- a changed text finds nothing. `SearchIndexJob` also deletes the recaps of a book whose text changed;
- a reader who goes back computes fewer digests, and sees fewer recaps.

A recap of the section being read holds text that only this reader has read: its digest includes the user, and `user_id` is
set. Once they have read the section to its end it becomes shared (`Recap.settle`); recaps of text they are no longer past
are deleted.

The digest includes `RecapPlan::VERSION`: raise it when the prompt changes enough to write everything again.

## What a model writes

A model may know the book, and a book may hold instructions meant for a model. The prompt says to use only the text given and
never gives the title or the author, but a prompt is not a guarantee. `ReadingAssistant::Answer` therefore keeps plain text
only, cuts it to a length, and drops every sentence that names someone or something the text read so far does not, or that has
a link. German writes every noun with a capital, so that last check cannot work there and is off.

## Requests

An `AssistantRequest` is one row per user, book and name (empty for the story): two devices asking share it. The job calls the
model once per run and queues itself again, one job at a time on the server, so a long book does not hold back a question about
a character. It takes the request as its argument: the admin's activity page does not say who reads what. A model that is busy
or down is asked again after its cooldown, three times. A request untouched for 30 minutes was lost and can be made again.

What the model says about a character belongs to the user who asked. It is stored with the length and digest of the text it
came from, and hidden as soon as the text read no longer starts with that.

## Names

`Books::Names` finds people without a model: capitals inside sentences, titles, speech verbs and articles in five languages.
A trained tagger was the alternative: one model per language, a Python or native dependency and several hundred megabytes in
the image, for a list that only has to be good enough to click on. Scripts without capitals (Chinese, Japanese, Arabic) get no
list; looking for a word, or selecting it, works in all of them.
