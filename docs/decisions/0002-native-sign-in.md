# 0002: Sign-in for native clients

A native client gets its own API token (named, listed and revocable in the account) in one of two ways:

- **Password**: `POST /api/v1/session`.
- **Magic link**, when the server sends email: the web magic link with a PKCE exchange (RFC 7636, method S256).

Signing out (`DELETE /api/v1/session`) revokes the token that sends the request.

## Magic link flow

1. The client creates a random `code_verifier` (43 to 128 characters), keeps it, and sends its SHA-256 as `code_challenge`
   with the email address to `POST /api/v1/magic_link`. The answer is always `202`.
2. The email links to `/native_sign_in/:token` on the same server. `GET` only shows a confirmation button.
3. The button (`POST`) uses up the link and opens `snugread://sign-in?code=...`. The browser is not signed in.
4. The client sends the code, its verifier and a token name to `POST /api/v1/magic_link/exchange` and gets the token.

The link lasts 15 minutes, the code 2 minutes. Both work once: they are signed with the user's
`magic_link_consumed_at`, which changes at steps 3 and 4. Using any link also invalidates the other pending ones.

A client should only accept a code while it waits for one, and send it only to the server it asked.

## Why a custom scheme

Universal Links and App Links need the domain to be declared inside the app, which is impossible with self-hosted
domains. Any app can register `snugread://`, so the redirect is considered public and proves nothing by itself.

## Threats

| Threat | Answer |
| --- | --- |
| Another app receives the redirect, or the code leaks | Useless without the verifier, which never leaves the client before the exchange |
| A mail scanner opens the link | `GET` changes nothing |
| The email is read by someone else | Same exposure as the web magic link, but the code still needs the verifier of the client that asked |
| Someone injects their own code to sign the client in to another account | The exchange fails: the code carries another challenge |
| A code or a link is replayed | Compare-and-set on `magic_link_consumed_at`, in the same transaction as the token |
| Someone asks for a link for another person's address and waits for them to confirm | The code opens on the device of the person who confirms, never on the requester's. The page says to continue only after asking for the link |
| Finding out which accounts exist | Same answer for unknown and disabled accounts, on both endpoints |
| Guessing passwords through the API | Same limits and same counters as the web forms |

Remaining risk: a malicious app installed on the user's own device can ask for a link itself, then receive the code if
the user confirms a request they did not make. No custom scheme flow prevents this; the confirmation page is the only barrier.

## Special cases

- No account on the server yet: `409 setup_required`. The first account is created in the browser.
- The server sends no email: `404 magic_link_unavailable`.
- A user who has not finished the welcome steps can sign in: these steps only set preferences.
