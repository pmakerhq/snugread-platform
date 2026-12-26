# 0013 - Demo mode

Status: accepted (2026-12).

## Context

People want to try SnugRead before they install it, on the web and in a native client, which is nothing without a server.

## Decisions

**An account for each visitor, not a shared one.** A shared account would have to be read-only: no position, no
highlight, no collection, which are what a demo should show. It would also show each visitor what the last one wrote.
`Demo.start!` creates a member account whose password nobody knows, so only its session or its token opens it.

**Deleted a day later.** `users.expires_at` is only set for these accounts, which stop working then (`User.active`).
`Demo.purge!` runs every hour and deletes those that are due, with all they hold, also after the mode was turned off.
There are no database snapshots on a demo server: they would keep them. An account created by an admin has no such
date: it stays, which suits someone who needs a fixed email address and password.

**Visitors do not meet.** Nothing is shared on a demo server: neither notes nor stopping points
([0010](0010-reading-together.md)). The models refuse it, so the pages and the API cannot differ. It applies to every
account, to keep one rule.

**The books stay as they are.** Members never could edit or delete a book. On a demo server they cannot upload either
(`User#can_upload?`), chunks included: these would fill the disk.

**For native clients,** `POST /api/v1/demo_session` answers with a token, like a sign-in, and with the email address of
the account. Any other server answers 404 (`demo_unavailable`).

**The size is bounded.** 10 accounts per hour and address (an IPv6 network counts as one), web and API together, and 500
at a time. An account holds 200 highlights, bookmarks, collections, reading lists and saved filters at most
(`LimitedInDemo`), which also keeps its deletion short: SQLite has one writer at a time.
