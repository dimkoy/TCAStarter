# UI cases: app shell

Format: ID / precondition / steps / expected / status. Run by hand or by an agent
on the simulator (RocketSim). Deep links are opened like this:
`xcrun simctl openurl booted "<url>"`. The system asks "Open in …?" — tap Open.

| ID | Precondition | Steps | Expected | Status |
|---|---|---|---|---|
| SH-01 | Cold start, network available | Launch the app | Feed tab, a loader, then the list of posts | ✅ 2026-09-28 |
| SH-02 | Feed loaded | Scroll to the end | A loader spins at the bottom and the next page loads, no duplicates | ✅ 2026-09-28 |
| SH-03 | Feed loaded | Pull the list down | The system spinner spins while the request runs, the list is refreshed | ⬜ |
| SH-04 | No network, cold start | Launch | Error screen with "Try again"; retry works once the network is back | ⬜ |
| SH-05 | Feed | Tap a post | The detail screen opens in the Feed stack | ✅ 2026-09-30 |
| SH-06 | Detail screen | Tap a tag chip | The tag list opens (title `#tag`) in the same stack | ✅ 2026-09-28 |
| SH-07 | Detail screen | Trash → Delete | "Post deleted" toast, the screen closes itself, the post disappears from the tag list, the feed and search | ✅ 2026-09-28 |
| SH-08 | Tab stack is not empty | Tap the active tab | The stack returns to the root | ✅ 2026-09-28 |
| SH-09 | Feed stack is not empty | Switch to Settings and back | The Feed stack is preserved | ⬜ |
| SH-10 | Search tab | Type "love" | Results appear after a pause. Clearing the field resets the results | ⬜ |
| SH-11 | Any tab | `tcastarter://search?q=love` | The Search tab opens with the query "love" and results | ✅ 2026-09-28 |
| SH-12 | Search tab is open | `tcastarter://posts/5` | The detail screen of post 5 is pushed onto the **current** tab's stack | ✅ 2026-09-28 |
| SH-13 | Settings stack is not empty | `tcastarter://settings` | Settings tab, stack at the root | ⬜ |
| SH-14 | Any | `tcastarter://posts/999999` | Detail screen with "This post no longer exists." and a retry button | ⬜ |
| SH-15 | Settings | Theme → Dark | The dark theme applies immediately and persists after a relaunch | ✅ 2026-09-30 (Dark → System immediately restored the light theme, iOS 27) |
| SH-16 | Settings | "Show test toast" | A green toast at the top, hides after ~3 s, hides immediately on tap | ✅ 2026-09-30 |
| SH-17 | Launch with `-UseMockAPI` | Launch | A list of 45 mock posts, no network | ⬜ |
| SH-18 | Search tab | Type three spaces | The "Search posts" hint, not a loader | ✅ 2026-09-29 |
| SH-19 | Search tab, network off | Type "love", wait for the error, turn the network on, "Try again" | Error screen with retry, results after the retry. Typing the same text again also searches | ⬜ |
| SH-20 | Feed loaded, network off | Scroll to the end | Error toast, "Couldn't load more. Retry" at the end of the list, requests don't repeat on their own. Once the network is back, the button loads the page | ⬜ |
| SH-21 | A post is open in the stacks of two tabs | Delete it in one tab, switch to the other | A "This post was deleted" placeholder there, no delete button | ⬜ |
| SH-22 | Tag list with no posts | Pull down | Pull-to-refresh works | ⬜ |
| SH-23 | Search tab, keyboard open | Tap an empty area | The keyboard hides | ✅ 2026-09-29 |
| SH-24 | Feed loaded | Tap a tag chip **in a feed row** | The tag screen opens, not the post detail | ✅ 2026-09-30 |
| SH-25 | Search results, field focused | Tap a tag chip in a result row | The tag screen opens, not the post detail. In RocketSim tap the chip by `--id`: `--label '#tag'` also matches the row's label | ✅ 2026-09-30 |
| SH-26 | VoiceOver on, Feed | Focus a row, swipe up/down through the actions | The row is announced as a button; a double tap opens the post; the actions include "Open #tag" for every tag | ⬜ |
| SH-27 | VoiceOver on, a toast is visible | Focus the toast, double tap | The toast closes | ⬜ |
| SH-28 | Feed loaded, network off | Pull the list down | Error toast, the posts stay. The end of the list still shows a loader, not "Couldn't load more" | ⬜ |
| SH-29 | Detail screen, mock with a long delay | Delete → confirm, swipe back right away | No back button and the swipe doesn't work while the deletion runs; afterwards a toast and the screen closes | ⬜ |
| SH-30 | Tag screen, 1 of 2 pages loaded | Delete all posts of the page from their detail screens | The remaining posts load instead of "No posts yet" | ⬜ |
| SH-31 | The `#swift` screen is open | Tap the `#swift` chip in a row / `tcastarter://tags/swift` | A second `#swift` screen is not pushed | ⬜ |
| SH-32 | Search tab | Search for "c++" | The request goes out as `q=c%2B%2B`, results for "c++", not for "c" | ⬜ |
