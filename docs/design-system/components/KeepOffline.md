# KeepOffline

"Keep on this device": keeps one book for reading without network, shows the download, then says that the book is there.

## When to use

- Book page, in the row of actions (`:button`).
- Card menu, last item after a separator (`:menu`).

When not to use:

- Anything that stores data on the server.
- Bulk actions: a device has little space, books are kept one by one.

## ViewComponent

`Sr::KeepOfflineComponent`

| Param | Values | Default |
| --- | --- | --- |
| `book:` | A book the web reader can open; nothing is rendered for others | (required) |
| `variant:` | `:button`, `:menu` | `:button` |

`Reader::SyncPillsComponent` (`compact:`) goes with it in the reader bars: "Offline, saved here" (`signal-slash`) and "Progress
not saved" (`exclamation-triangle`, warning). `compact: true` shows the icon alone below 640px, with the words in `title` and
for screen readers, where the bar is already full of buttons.

## States

The server cannot know what a browser holds: every state is rendered `hidden` and the `keep-book` controller shows one.

| State | `:button` | `:menu` |
| --- | --- | --- |
| Browser cannot keep books (no HTTPS) | Nothing | Nothing |
| Not kept | Secondary button, `arrow-down-on-square` | Same, as a menu item |
| Downloading | Progress with percent, Cancel | "Cancel the download" and the percent |
| Waiting for the network | Same, plus a warning pill | Same as downloading |
| Failed | The button again, plus a warning pill with the reason (space, download, no longer in the library) | The item again |
| Kept | Success pill "On this device" and a `trash` IconButton | "Remove from this device" |

## Storage gauge

`.sr-gauge` with `.sr-gauge__fill` is the shelf plank of the brand used as a meter: 14px, 4px radius, `--shelf` on a 28% tint of itself.
Only on the "On this device" page, always under the words that give the same figure.

```html
<div class="sr-gauge" role="meter" aria-label="Space used on this device" aria-valuemin="0" aria-valuemax="100" aria-valuenow="12">
  <div class="sr-gauge__fill" style="width: 12%"></div>
</div>
```

## Accessibility

- Focus follows the state: after Enter on "Keep on this device" it lands on Cancel, then on Remove.
- The download is a `progressbar` with its label; reasons are in a `role="status"` pill, icon and words.
- Removing asks nothing: the book stays in the library and can be kept again.

## Don't

- Don't call it "download": Download saves a file outside SnugRead.
- Don't show "On this device" before every byte is there.
