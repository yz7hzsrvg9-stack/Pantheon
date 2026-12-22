# Changelog

## 2.1 — 22 December 2026

Built with Xcode 3.1.4, and Anthropic's model list confirmed working by the owner on a MacBook.

- **Anthropic Workspace ID** (optional, Anthropic only): a field in Preferences, sent as the `anthropic-workspace-id` header with every request to Anthropic (model list, Test / Refresh, chat, search query and image requests). Anthropic requires it when an API key belongs to the whole organisation. Left blank, no header is sent; no other provider ever receives it.
- **Anthropic model list**: Test / Refresh sends the `anthropic-version` header that Anthropic's model list service requires. Before, it could fail with error 400, "header is required".
- **The model is always the user's choice**, for every provider. Pantheon no longer picks the first model of a list or a built-in one, and no longer replaces a saved choice that the list does not show. With none chosen, the menus say "Choose a model…" and Pantheon asks for one instead of sending. Until a provider's list has been fetched, its former built-in model is offered in the menu but not selected (Anthropic has none).
- **Preferences changes nothing until Save**: Test / Refresh uses the settings as typed, and Cancel discards them with any model list they fetched. Before, testing another Custom or Minerva address stored it at once, so after Cancel the saved API key could be sent to that address. Choosing a provider also took effect before Save.
- **Saved key and a changed address** (Custom and Minerva): Pantheon asks before Test / Refresh or Save sends the saved API key to a different server.
- **Saving a new API key and address**: if the Keychain refuses the key, the address is not changed either, and a message waiting for the key is no longer sent by a later Save; it stays in the input field.
- **Model lists** are dropped when the provider's address, key or Workspace ID is changed, and fetched again. The chosen model is kept.
- **Regenerate Reply** and **Continue from a Summary** no longer discard an edit in progress when they cannot send.
- **Provider error messages**: when a request, model refresh or image request is refused, Pantheon shows the provider's own explanation. Before, streaming replies showed only a status number.
- **Reasoning level**: a refused request is still sent again without the level, but the setting is no longer reset, and the notice appears only if the second request worked.
- **Web search query**: if a provider's error names `temperature` or `max_tokens`, the query is asked for again without that setting. Other errors are not retried.
- **Provider, model and key stay together**: a conversation always uses its own provider's models and key. Before, changing the provider in Preferences could give an open conversation another provider's model, and a message waiting for a key could be sent with another provider's key. A model chosen for a new conversation is also kept for its first message.
- **Stop** now ends the whole send, including a web search in progress; before, the remaining searches and the chat request still went ahead.
- **Saving Preferences during a model refresh** fetches the list again with the saved settings; before, the earlier settings' result was used.
- **Minerva**: the offer to look on the network appears only when Minerva cannot be reached, not when it answers with an error.

## 2.0 — 21 December 2026

Built with Xcode 3.1.4 and tested by the owner on a Power Mac G5, and on a second Mac with Minerva shared over the network.

- **Find Minerva on the network** (Minerva provider only): in Preferences, the row below the API base URL becomes "On network:", with a menu and a **Find** button. Find looks for Minerva's Bonjour announcement (`_minerva._tcp`) for five seconds, lists each Mac found by its computer name, and fills in the address (`http://<name>.local:<port><path>`, from the resolved host name and the TXT record's `path`, `/v1` if absent). If exactly one other Mac is found while this Mac is chosen, its address is filled in at once. The Mac running Minerva sees its own announcement and shows it as "This Mac" (`localhost`). The address field stays editable.
- **Offer after a failed request**: when Minerva is set to this Mac and does not answer, Pantheon looks on the network once per launch and, if it finds Minerva elsewhere, offers to use it. Test / Refresh suggests Find in the same case.
- Help explains Minerva on another Mac, including the firewall setting for `minerva-server`.
- Other providers, and the Custom provider's row, are unchanged.

Everything new is optional. With no new choice made, every request a 1.1 user sends is the same as in 1.1, and existing conversations and settings are read unchanged (new information is stored as extra keys that 1.1 ignores; no migration).

- **Minerva**, the optional local AI (a separate app): a Minerva provider in Preferences, at `http://localhost:8642/v1` by default and editable for a Minerva on another Mac. Pantheon recognises Minerva only through its own `/models` entries (`owned_by: "minerva"`), for the Minerva provider or a Custom endpoint, and adapts to the features Minerva lists. For Minerva only: a conversation ID with each request (Minerva's saved conversation state), reading progress in the status line, the Mac's date and time saved with each message, chat only (attachments refused where Minerva does not take them; no image generation), a bounded context with a notice when older messages are left out, and a short External Knowledge wrapper with the disagreement sentence and no model call to write the search query.
- **Patience with Minerva**: for Minerva requests only, Pantheon now waits up to 5 minutes for data instead of 12 seconds, as an older Mac can be silent for a while as it reads a long prompt. Stop still ends a request at once. Every other provider and server keeps 1.1's limits.
- **Locai Labs** now uses its new address, `https://api.locai.computer/v1`.
- **Tavily for Minerva**: `include_answer: "basic"`, at most three results, no page text. Tavily's answer is shown at once, credited to Tavily with its source links, and Minerva receives only that answer and the source list. Other search services are cut to about 300 tokens for Minerva. Cloud models keep 1.1's search behaviour.
- **Edit Previous Message** (Command–Option–E, Esc cancels) and **Regenerate Reply** (Command–Option–R), for every provider. Sending an edit replaces that message and everything after it. A failed or stopped regeneration keeps the previous reply.
- **Long conversations**: a one-time notice, and **Continue from a Summary**, which opens a new conversation with a summary written by the same model (one request, made only when chosen). The original conversation is not changed.
- **Reasoning level** per provider and model (Conversation > Reasoning), sent as `reasoning_effort` only when chosen. If a model rejects it, Pantheon retries without it, says so, and returns that model to Model Default.
- **Tokens and costs**: the status line shows the provider and model, the last reply's measured tokens and the conversation's total; the tooltip gives cached tokens, Minerva's timings and web-search counts. Costs come only from prices the user enters (Conversation > Model Prices…); blank means unknown, never zero.
- **Help**: new topics for Minerva, editing and regenerating, long conversations, reasoning level, and tokens and costs.
- **New Dock icon** with transparency (all classic icon sizes, 16 to 512 pixels, as in 1.1), built from the master PNG with Minerva's icon tool (`Tools/make-icns.m` in Minerva's source).
- **Landscape About window** with the new artwork, replacing the standard About panel.

- **Source tree tidied**: the old wolfSSL build snapshots and qualification logs under `ThirdParty/wolfSSL/Testing`, and the duplicate `Artwork/Pantheon.icns`, were removed. They remain in the history at the 1.1 commit. The app links the same `ThirdParty/Lib/libwolfssl.a` as 1.1, and the wolfSSL source archive is kept, as its licence requires.

## 1.1 — 2026-08-19

Universal/Tiger and local-endpoint update:

- converted the Xcode 3.1.4 project from PowerPC-only output to a 32-bit Universal `ppc + i386` application while retaining the Mac OS X 10.4 deployment target and 10.4u SDK;
- built a Tiger-compatible i386 wolfSSL 5.7.6 slice with GCC 4.0 against the Mac OS X 10.4u SDK and combined it with the previously qualified PowerPC slice;
- installed architecture-specific wolfSSL `options.h` configuration behind a compile-time `ppc` / `i386` selector so each architecture receives the configuration it was built with;
- added plain HTTP transport for trusted local/LAN Custom OpenAI-compatible endpoints while preserving wolfSSL HTTPS for Internet endpoints;
- made the Custom-provider API key genuinely optional: a blank key sends no `Authorization` header and is accepted by Test / Refresh and normal requests when the endpoint permits unauthenticated access;
- corrected HTTP `Host` header construction for non-default ports and IPv6 authorities;
- tightened streamed tool-call handling so a missing tool-call ID is treated as malformed protocol data rather than inventing an ID;
- qualified the Release Universal build on an Intel Mac running Mac OS X 10.5.8 Leopard;
- qualified the Universal Release build on a PowerPC G5, with behaviour matching the prior PowerPC-only build;
- qualified unauthenticated Custom `/models` discovery and Chat Completions end-to-end against a controlled plain-HTTP LAN test server;
- retained the wolfSSL Universal-build qualification/provenance evidence under `Source Files/ThirdParty/wolfssl/Testing/` while removing disposable build intermediates.

## 1.0 — 2026-08-09

Final release-candidate qualification:

- restored AI-assisted focused-query planning for External Knowledge Ask First;
- corrected Ask First `NSAlert` consent handling;
- hardened fresh-evidence correction requests against stale assistant-answer anchoring;
- fixed destructive Reset App so the encrypted archive and conversation master key are removed synchronously before unlock;
- made destructive reset fail closed if protected data cannot be erased;
- raised the conversation-sidebar minimum width to prevent button-title clipping;
- corrected attachment Remove-button sizing on Tiger;
- qualified Pantheon on a 500 MHz iBook G3 with 640 MB RAM running Mac OS X 10.4.11 Tiger;
- verified image upload/multimodal input; generated-image output remains explicitly documented as implemented but not fully provider-qualified.

## Pantheon 1.0 — 2026

Initial public release.

Highlights include native PowerPC/Tiger chat, multiple AI providers, streaming responses, encrypted local conversations, Keychain credentials, multimodal JPEG/PNG/PDF input, Finder drag-and-drop attachments, External Knowledge modes, Markdown rendering, Services integration, speech, export, application locking and Tiger-oriented networking/security hardening.
