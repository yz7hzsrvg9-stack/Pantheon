# Pantheon 2.0 — Engineering Report (first implementation pass)

**Date:** 21 December 2026
**Baseline:** Pantheon 1.1, commit `cdd94ef` ("Pantheon 1.1 Universal Tiger and local endpoint update")
**Candidate:** branch `pantheon-v2` in the same repository
**Minerva baseline:** `Minerva-PPC-R2`, commit `46527d6` (engine `engine/server.c`)

## What changed, and where

All changes go through Pantheon 1.1's existing code paths. No new source files, dependencies, threads or storage formats.

| Area | Change |
| --- | --- |
| `GB1AppDelegate.m` | Minerva provider preset; Minerva recognition through `/models`; Edit Previous Message, Regenerate Reply, Continue from a Summary; reasoning level; usage totals and user-entered prices; status line; landscape About window; Help topics. `-actuallySendMessage:apiKey:` is split in two at the point the user message is appended, so Regenerate and the summary reuse the unchanged second half. |
| `GB1Network.m` | The SSE parser passes Minerva's `minerva.progress` events to the caller and keeps Minerva's timing figures beside `usage`. Other servers never send either. |
| `GB1ExternalKnowledge.m` | `+retrieveConciseForQuery:…` for Minerva: Tavily with `include_answer: "basic"` and three results, otherwise the 1.1 search cut to 1,200 characters. The 1.1 method is untouched. |
| Resources | New `Pantheon.icns` (same icon types as 1.1's), `About-Artwork.png` added to the project. |
| Docs | Help, README, CHANGELOG, BUILDING, this report, the qualification checklist. Version 2.0 in `Info.plist`. |

## Minerva contract, as implemented in Minerva's source

Read from `engine/server.c` and `engine/convcache.h`, not from the design notes:

- `GET /v1/models`: entries with `owned_by: "minerva"` and a `minerva` object (`name`, `version`, `context_length`, `max_tokens_default`, `features`: `stream`, `progress`, `conversation_id`, `usage`, and `long_prompts` for Flex).
- `POST /v1/chat/completions`: text-only system, user and assistant messages; tools and attachments rejected with a plain message. Extra fields `conversation_id` and `minerva_progress`. Unknown fields such as `stream_options` are ignored.
- Saved state is matched on exact token prefixes, so a mismatch costs time, never correctness. Pantheon therefore needs no special invalidation: an edit or regeneration changes the prefix, and Minerva reads from the last point that still matches. The conversation ID only scopes Minerva's saved states, and Pantheon uses its own conversation ID, so conversations never share state.
- Stop is closing the connection, which Pantheon 1.1 already does; Minerva stops at once, in prompt reading as well.
- No authentication; listens on this Mac only unless its sharing switch is on.

Pantheon keeps each Minerva request's text stable from turn to turn so that saved state applies: the date and time are saved with each message rather than generated afresh, saved search results are not re-inserted for Minerva, and the bounded context moves its start point only when the conversation outgrows the window.

## Decisions taken within the work order

- **Minerva is a provider preset, not a new transport.** It uses the Custom provider's existing plain-HTTP path for local/LAN addresses.
- **Edit and Resend is keyboard-driven** (a menu item that steps back one message at a time) rather than clickable bubbles, because the transcript is one `NSTextView`. It removes the edited message and everything after it only when the edit is sent.
- **Regenerate keeps the previous reply** if the new one fails or is stopped.
- **Search budget for Minerva: 1,200 characters (about 300 tokens).** At the measured G5 reading rate of about 3.3 tokens a second this is about 90 seconds, against about 15 minutes for 1.1's 12,000-character context. Tavily's own answer is usually 50–200 tokens.
- **Long-conversation thresholds:** cloud 32,000 estimated tokens; Minerva three quarters of its context window. Minerva leaves out the oldest turns when the request would exceed the window less a 1,024-token reply allowance, down to 60% of it. To be tuned in testing.
- **Reasoning levels offered:** Model Default (nothing sent), None, Minimal, Low, Medium, High.

## Tests actually run

- Modern-clang syntax check (`-fsyntax-only -Wall`) of the three changed Objective-C files, on 1.1 and on 2.0. **Result:** no new errors or warnings. The four errors in both come from the wolfSSL architecture guard on an Apple-silicon host and are expected.
- The new icon: icon types match 1.1's (`is32/s8mk`, `il32/l8mk`, `ih32/h8mk`, `it32/t8mk`, `ic08`, `ic09`); transparent corners confirmed in the 128-pixel mask.
- Project file: `plutil -lint` passes.

**Not yet run:** an Xcode 3.1.4 build, any run of the app, any live provider, Minerva or Tavily request. Modern clang does not prove Tiger API availability, so every Cocoa call added was checked by hand against Tiger (for example `-replaceOccurrencesOfString:…` is used instead of the 10.5-only `-stringByReplacingOccurrencesOfString:`). The qualification checklist covers the rest.

## Not done in this pass

- **Bonjour discovery** of Minerva: added after the owner's G5 sign-off. See the next section.
- **Pantheon Code's model-selection layout and Help viewer:** not adopted. The status line now names the provider and model, and the existing Help window has the new topics.
- **Automated request-by-request regression tests** against 1.1: the project has no test target. The principle is enforced in code instead (every new request field is added only under a new choice or a recognised Minerva, and messages without new keys are sent as the same objects), and section 2 of the checklist covers it on the hardware.
- **Minerva performance figures on the G5:** need the owner's G5 (checklist section 5).

## Bonjour discovery of Minerva (after the G5 sign-off)

Minerva provider only. `NSNetServiceBrowser` browses `_minerva._tcp.` in `local.` for five seconds on the main run loop (also scheduled in the modal-panel mode), and each result is resolved with `-resolveWithTimeout:`. The address is built from `-hostName`, the port from the resolved socket addresses (`-[NSNetService port]` is 10.5-only), and `path` from the TXT record (`/v1` if absent); raw addresses are never put in the URL. A result is "This Mac" when its host name matches this Mac's or one of its IPv4 addresses belongs to this Mac (`getifaddrs`), and then uses `localhost`. The browser and resolves are stopped when the search ends, when the provider changes and when Preferences closes. The controls reuse the Custom model row, hidden for other providers.

**Tested here:** modern-clang syntax check with no new diagnostics; and a small test program built from Pantheon's own helper code and address-building method, run on a MacBook Pro on the owner's network, which found "David Robinson's MacBook" and produced `http://david-robinsons-macbook.local:8642/v1`. **Not tested:** the Preferences controls and the failure offer in the built app, Tiger, and a request to that address (a direct connection from the test Mac was refused, which points to the MacBook's firewall or the test Mac's Local Network permission). Checklist section 6a covers these.

## Release-blocking items

1. A clean Xcode 3.1.4 Release build.
2. Checklist sections 2 (no change for 1.1 users) and 5 (Minerva) on the G5.
3. An independent review of this diff.
