# Pantheon for Mac OS X Tiger — Technical Capability and Architecture Reference

**Technical snapshot:** 9 August 2026  
**Release baseline:** Pantheon 1.0 — locked implementation reference  
**Application:** Pantheon  
**Developer:** David Robinson  
**Licence:** GNU General Public License v2.0 or later (GPL-2.0-or-later)  
**Primary target:** Mac OS X 10.4 Tiger on PowerPC  
**Implementation:** Native Cocoa / Objective-C, programmatic AppKit UI  
**Reviewed source set:** final release-candidate source and supplied runtime resources

---

## 1. Purpose and Scope

Pantheon is a self-contained native AI chat client designed to make contemporary AI services usable from PowerPC Macs running Mac OS X 10.4 Tiger.

The application is not a web wrapper and does not depend on a modern browser engine. Its user interface is built with AppKit, its HTTP/TLS client is implemented within the application around a statically linked PowerPC build of wolfSSL, its JSON handling is implemented locally, and conversation data is persisted in an encrypted local archive.

This document describes the capabilities evidenced by the supplied source code and resources. It is deliberately technical rather than promotional. Where Tiger imposes an implementation constraint, that constraint and the workaround are called out explicitly.

---

## 2. Verified Development and Test Environment

### 2.1 Development machine and Xcode environment

Pantheon targets Mac OS X 10.4 Tiger, but **it was not developed using Tiger and Xcode 2.5**. The primary development, compilation and debugging environment was deliberately newer while retaining a Tiger deployment target.

The development machine is a:

- Late 2005 Power Mac G5
- Dual 2.3 GHz PowerPC G5
- 16 GB RAM
- SSD storage
- ATI Radeon X1900 graphics
- Xcode 3.1.4

The G5 is multi-boot and has also been used to test Pantheon builds under:

- Mac OS X 10.5 Leopard
- the community PowerPC build of Mac OS X 10.6 Snow Leopard

Development and debugging were performed with **Xcode 3.1.4 under Leopard**, while the project continued to compile against the Mac OS X 10.4 Universal SDK and target Mac OS X 10.4/PowerPC. This distinction is important: Tiger is the principal runtime target, not the development-toolchain limitation.

The UI and application code deliberately retain Tiger-era Cocoa and Objective-C conventions rather than depending on APIs or Objective-C runtime features unavailable on 10.4.

### 2.2 Verified PowerPC test systems

The completed Pantheon 1.0 release candidate has been exercised on a deliberately broad range of period PowerPC hardware.

| Hardware | CPU | RAM | OS / notes |
|---|---:|---:|---|
| iBook G3 “Snow” | 500 MHz PowerPC G3 | 640 MB | Mac OS X 10.4.11 Tiger; lowest verified system |
| 2nd-generation Titanium PowerBook G4 | 667 MHz PowerPC G4 | 1 GB | Mac OS X 10.4 Tiger |
| iBook G4 | 1.42 GHz PowerPC G4 | 1 GB | Mac OS X 10.4 Tiger and PowerPC Mac OS X 10.6 Snow Leopard |
| 12-inch Late 2005 PowerBook G4 | 1.5 GHz PowerPC G4 | 1 GB | Mac OS X 10.4 Tiger |
| Late 2005 PowerBook G4 | 1.67 GHz PowerPC G4 | 2 GB | Mac OS X 10.4 Tiger |
| Late 2005 Power Mac G5 | Dual 2.3 GHz PowerPC G5 | 16 GB | Primary development/test machine; SSD |

The 500 MHz iBook G3 is significant because it establishes a lower verified runtime target below the original G4 test floor. On that machine, Pantheon successfully exercised conversation search, folders, menu/window sizing, text-size controls, image upload, file attachment, External Knowledge and a substantial Gemini response to an uploaded technical Markdown document. In the observed test, the full response arrived in approximately seven seconds.

For comparison, the same document/prompt was also tried through Gemini on a modern MacBook Pro and returned in approximately four seconds. This is not a controlled benchmark of inference speed, but it demonstrates that Pantheon’s native PowerPC request construction, TLS, upload, parsing and rendering overhead remains practical even on the 500 MHz G3.

The wolfSSL/wolfCrypt 5.7.6 PowerPC library used by Pantheon was compiled natively from source in Terminal on Mac OS X 10.4 Tiger using the Tiger-era Apple developer command-line toolchain. Pantheon itself was developed and built through Xcode 3.1.4 with the Mac OS X 10.4 Universal SDK/Tiger deployment target.

---

## 3. Architectural Overview

Pantheon is divided into a small number of focused native components:

| Component | Responsibility |
|---|---|
| `main.m` | Manual Cocoa application bootstrap without nib loading |
| application delegate | Main application coordinator, menus, windows, chat workflow, conversations, preferences, models, speech, attachments, export and app-lock UI |
| network layer | TCP, HTTP/1.1, wolfSSL TLS, certificate validation, SNI, chunked transfer handling, SSE streaming and cancellation |
| JSON compatibility layer | Local JSON serializer and parser |
| External Knowledge layer | Search-provider and Wikipedia/DuckDuckGo retrieval, normalization, caching and context construction |
| `KeychainManager` | Tiger-compatible Security.framework Keychain wrapper |
| `DataEncryptor` | Versioned authenticated AES-256-GCM conversation encryption, with legacy AES-CBC read/migration support |
| `AppLockManager` | PBKDF2-HMAC-SHA256 password-verifier generation, legacy verifier migration and application lock state |
| Markdown renderer | Lightweight native Markdown-to-`NSAttributedString` rendering |
| bubble text view | Custom message-bubble drawing in the AppKit text system |
| search field | Tiger-compatible search-field behavior |
| background view | Native background view |
| Services plist additions | Mac OS X Services integration |
| `cacert.pem` | Bundled CA trust store used by wolfSSL |
| `libwolfssl.a` | Statically linked PowerPC wolfSSL library |

The application intentionally avoids a number of later macOS technologies. It does not require WebKit for its principal interface, Grand Central Dispatch, `NSOperationQueue`, `NSURLSession`, modern JSON APIs, modern Keychain convenience APIs, or a nib-driven application delegate.

---

## 4. Native Application Bootstrap and UI Construction

### 4.1 No nib dependency

`main.m` does not call `NSApplicationMain()`.

Instead, Pantheon:

1. Creates an autorelease pool.
2. Obtains the shared `NSApplication`.
3. Instantiates the Pantheon application delegate.
4. Assigns the delegate directly.
5. Enters the AppKit run loop with `[NSApp run]`.

This allows the entire interface and menu system to be constructed programmatically and avoids relying on `MainMenu.xib` for delegate wiring or interface creation.

### 4.2 Programmatic menu bar

The application constructs its own native menu hierarchy, including application, File, Edit, Conversation and Help functionality.

The Edit menu explicitly uses Cocoa's responder chain for standard operations such as:

- Undo / Redo
- Cut
- Copy
- Paste
- Select All

This is important on the target platform because standard text editing shortcuts are not assumed to work correctly when the menu bar is constructed entirely in code unless the expected responder-chain menu actions exist.

### 4.3 Main window structure

The principal window is a split-view design:

- **Left pane:** conversation management sidebar
- **Right pane:** chat transcript and message composer

The divider has a custom Tiger-compatible visual grip and a persisted position.

The sidebar contains:

- conversation search
- conversation filters
- folder rows
- conversation rows
- Easy View status indicators
- New, Rename and Delete controls

The chat area contains:

- transcript
- per-conversation model selector
- text input
- attachment controls
- token/request status
- Send/Stop control
- optional Stop Speech control

---

## 5. AI Provider Support

Pantheon 1.0 presents five provider modes in a deliberately vendor-neutral order:

1. **Anthropic**
2. **Google**
3. **Locai Labs**
4. **OpenAI**
5. **Custom**

### 5.1 Built-in endpoints

The final provider presets define:

- Anthropic: `https://api.anthropic.com/v1`
- Google OpenAI-compatibility endpoint: `https://generativelanguage.googleapis.com/v1beta/openai`
- Locai Labs: `https://api.locailabs.com/v1`
- OpenAI: `https://api.openai.com/v1`

The **Custom** provider accepts:

- a custom HTTPS API base URL
- a custom fallback model identifier
- its own API key

Anthropic is implemented on a best-effort basis through its OpenAI-compatible interface. It is included as a normal preset even though the release candidate has not yet been validated with an Anthropic API key.

### 5.2 Protocol model

Pantheon treats configured AI providers through a common OpenAI-compatible Chat Completions layer.

For each provider Pantheon derives or stores:

- host
- port
- `/chat/completions` path
- `/models` path
- fallback model
- provider-specific Keychain service
- cached model list
- selected default model

The design principle is **capability-permissive rather than provider-restrictive**. Pantheon implements useful OpenAI-compatible protocol features once and allows each provider/model to accept, ignore or reject them according to its own implementation.

This is the same principle used for multimodal input: a provider that supports JPEG/PNG/PDF content can use it immediately; a provider that does not is not used as a reason to withhold the feature from providers that do.

### 5.3 Legacy provider-name migration

The final provider naming is shorter and vendor-neutral:

- `Google Gemini` → `Google`
- `Custom OpenAI-Compatible` → `Custom`

Pantheon canonicalises these legacy stored names so existing preferences, conversations and Keychain credentials continue to resolve correctly after upgrading. Existing users are not forced to re-enter working credentials merely because the visible preset names changed.

### 5.4 Per-conversation provider retention

A conversation records its AI provider. A new, empty conversation may adopt a newly selected global provider before its first message; once the conversation contains messages, its provider is deliberately retained.

This prevents an existing conversation from silently changing backend simply because the global preference changed.

---

## 6. Model Discovery and Model Selection

Pantheon can discover models dynamically from the selected provider's `/models` endpoint.

### 6.1 Test / Refresh

Preferences includes a **Test / Refresh** action that:

- checks whether a usable API key is present
- performs a model-list request
- parses returned model identifiers
- updates the cached provider model list
- reports connection status
- falls back to a known model if the provider returns no usable identifiers

### 6.2 Cached model lists

Discovered models are cached in `NSUserDefaults` on a per-provider basis.

If no cached models are present, Pantheon uses the provider's fallback model.

### 6.3 Conversation-level model choice

Each conversation can store its own selected model.

The selector supports an **Automatic** mode. In Automatic mode Pantheon prefers:

1. the first cached discovered model, or
2. the provider's fallback model if no discovered model is available.

The model choice is persisted with the conversation rather than existing only as a session setting.

---

## 7. Custom HTTP and TLS Networking Stack

One of Pantheon's most significant compatibility layers is network layer.

Tiger's original networking and TLS environment is not relied upon to provide the modern HTTPS capabilities required by current AI endpoints. Pantheon instead performs TCP and HTTP operations itself and uses wolfSSL for the TLS layer.

### 7.1 Socket connection handling

The network layer uses BSD sockets and `getaddrinfo()`.

It attempts:

- IPv4
- IPv6

Connection establishment uses non-blocking `connect()` plus `select()` to impose a connection timeout.

After connection, socket receive and send timeouts are installed.

The implementation gives Wikipedia longer timeout values than the general API path.

### 7.2 TLS implementation

Pantheon creates a wolfSSL client context with `wolfTLS_client_method()`.

The connection setup includes:

- peer certificate verification
- loading a bundled CA certificate file
- TLS Server Name Indication (SNI)
- hostname/domain verification
- binding wolfSSL to the connected socket
- explicit handshake error reporting

The supplied wolfSSL build configuration enables TLS 1.3 support and disables old TLS protocols.

### 7.3 Bundled and user-selected CA trust stores

Pantheon's default trust source remains the `cacert.pem` stored inside the application bundle. The bundled file was derived from curl’s maintained Mozilla CA certificate extract (`curl.se/ca/cacert.pem`); a PEM-only copy was produced by extracting the certificate blocks before bundling. This keeps normal HTTPS validation independent of Tiger's aging system certificate store and prevents Pantheon from silently trusting a certificate bundle merely because a writable file appeared elsewhere on the user's account.

For long-term maintainability, Pantheon also provides an **explicit opt-in custom CA bundle** facility. The user must enable the option in Preferences and deliberately select a `.pem` file through an `NSOpenPanel`. The enabled state and selected absolute path are stored as separate preferences.

Before a custom bundle becomes active, Pantheon asks wolfSSL to load and validate it. When custom trust is enabled, the network layer uses that selected bundle instead of the bundled default. If the selected file later disappears or becomes invalid, Pantheon reports a trust-store error rather than silently changing back to another trust source.

This design preserves the application-bundle CA as the secure default while giving Pantheon a renewable trust source years after release. A future user can therefore replace an obsolete CA set without recompiling Pantheon or rebuilding wolfSSL, while the change remains an explicit trust decision rather than a predictable writable-path override.

### 7.4 HTTP/1.1 implementation

Pantheon constructs HTTP requests itself.

Supported request features include:

- GET
- POST
- `Host`
- bearer `Authorization`
- caller-supplied headers
- JSON `Content-Type`
- `Content-Length`
- `Connection: close`

Header names and values supplied by callers are screened for CR/LF injection before being added to a request.

### 7.5 HTTP response parsing

The network layer parses HTTP response headers and body locally.

It supports:

- HTTP status-code extraction
- regular body responses
- `Content-Length`
- `Transfer-Encoding: chunked`
- explicit de-chunking
- structured transport and parse errors

The implementation is deliberately HTTP/1.1-oriented and does not attempt to use HTTP/2.

---

## 8. wolfSSL PowerPC Build

The supplied `build-wolfssl-tiger.sh` script targets wolfSSL 5.7.6.

### 8.1 Build target

The script verifies that it is running on a PowerPC architecture before building.

Compiler flags include:

```text
-O2
-arch ppc
-mmacosx-version-min=10.4
-fno-common
-DWOLFSSL_NO_ASM
```

### 8.2 wolfSSL configuration

The build is configured as:

- static library
- no shared library
- TLS 1.3 enabled
- old TLS disabled
- SNI enabled
- ECC enabled
- AES-GCM enabled
- DTLS disabled
- examples disabled
- cryptographic tests disabled
- benchmarks disabled
- system CA certificate loading disabled
- alternate certificate chains enabled
- Single Precision maths enabled

The script explicitly ensures `WOLFSSL_SP_4096` is defined to support RSA-4096 operations in the 32-bit PowerPC build.

### 8.3 Resulting resource

The supplied `libwolfssl.a` is approximately 885 KB and is linked as a static archive, allowing the TLS implementation to ship with the application rather than requiring a separately installed wolfSSL runtime.

---

## 9. Streaming AI Responses

Pantheon supports incremental Chat Completions responses through Server-Sent Events.

### 9.1 SSE parsing

The streaming parser:

- accepts `data:` SSE records
- ignores unrelated SSE lines
- recognizes `[DONE]`
- parses each JSON event locally
- extracts `choices[0].delta.content`
- accumulates the complete reply while separately delivering visible fragments

### 9.2 PowerPC-oriented batching

Incoming text is not sent to AppKit one character or token at a time.

The network layer batches visible updates until either:

- the buffer reaches approximately 96 characters, or
- roughly 0.10 seconds have elapsed

The application then has a second main-thread buffering/drain mechanism for transcript updates.

This reduces redraw pressure and thread crossings on slower G4 hardware.

### 9.3 Final rendering pass

During generation, streamed text is displayed as plain text.

After completion:

1. the temporary streaming presentation is removed
2. the complete assistant message is stored
3. the finished message is inserted again using the normal renderer
4. Markdown formatting is applied once

This avoids repeatedly re-parsing and re-layouting Markdown while tokens are arriving.

### 9.4 Scroll behavior during streaming

Pantheon detects whether the transcript is near the bottom.

- If the user is already at the bottom, the view follows new streamed text.
- If the user scrolls upward to read earlier content, automatic following pauses.
- Returning to the bottom allows following to resume.

---

## 10. Request Cancellation

Only one active network request is permitted at a time.

While a reply is being generated:

- the Send control becomes **Stop**
- a second normal request is prevented
- model discovery and normal chat share the same request slot

Cancellation sets a shared cancellation flag and shuts down the active socket.

If a streaming reply has already produced text, Pantheon preserves the partial answer and records a notice that the response was stopped by the user.

This is a genuine transport cancellation rather than simply ignoring a reply after it arrives.

---

## 11. Threading Model

Pantheon uses `NSThread` rather than later concurrency frameworks.

This is a deliberate Tiger-compatible design.

Network work occurs off the main thread. UI work is returned to the AppKit thread using `performSelectorOnMainThread:`-style dispatch.

The streaming buffer is protected with `NSLock`, allowing the network side to append fragments safely while the main thread periodically drains and displays them.

This model avoids dependencies on:

- Grand Central Dispatch
- blocks
- modern operation queues

---

## 12. JSON Implementation

Pantheon includes its own JSON implementation in JSON compatibility layer.

It provides:

- object serialization
- array serialization
- string escaping
- numeric serialization
- boolean handling
- `null`
- dictionary parsing
- array parsing
- string parsing
- numeric parsing
- literal parsing
- whitespace handling
- explicit parse-error messages

### 12.1 Unicode support

The parser handles JSON `\uXXXX` escapes by decoding the four hexadecimal digits directly and appending UTF-16 code units to `NSString`.

Consecutive surrogate code units therefore remain representable through Foundation's UTF-16 string model.

### 12.2 Tiger-specific number handling

The code uses `strtoll()` rather than assuming newer `NSString` integer conversion APIs are available.

This is representative of the project's general compatibility approach: avoid APIs whose deployment availability post-dates Tiger.

---

## 13. Conversation Context and Sending

Pantheon maintains a complete mutable message history for each conversation.

Messages use role/content dictionaries compatible with Chat Completions concepts.

Normal request history includes the roles:

- `user`
- `assistant`
- `system`

Internal transcript notices are retained locally but are not indiscriminately forwarded as ordinary conversational roles.

### 13.1 Always-on system instructions

Preferences includes an optional global system instruction.

When populated, it is supplied with normal requests but is not inserted into the visible transcript.

### 13.2 Pending send after missing API key

If the user attempts to send before entering an API key:

- the message is retained
- Preferences is shown
- after a key is successfully saved, Pantheon can continue with the pending message

This prevents the user's typed prompt from being discarded by the credential flow.


### 13.3 First-launch setup flow

Pantheon treats the existing Preferences window as its first-run setup surface rather than adding a separate wizard.

On the first launch of a fresh installation:

1. the main chat window is created and shown
2. normal deferred startup completes
3. Preferences opens automatically
4. a dedicated `NSUserDefaults` flag records that first-run setup has been presented

On subsequent launches Pantheon opens directly to the normal chat interface and does not automatically reopen Preferences.

The first-run state is deliberately independent of conversation history or the presence of an API key. Removing a conversation or changing provider credentials therefore does not cause Pantheon to behave as though it has never been launched. Deleting the application's defaults/preferences, or changing the bundle identity, can legitimately cause the first-run flow to occur again.

---

## 14. Token Information

Pantheon displays prompt/token status where possible.

### 14.1 Local estimate

Because OpenAI-compatible providers do not expose a universal token-count endpoint, Pantheon maintains a conservative local estimate for broad provider compatibility.

### 14.2 Exact usage

For a non-streamed response, Pantheon parses the standard `usage` object when present:

- `prompt_tokens`
- `completion_tokens`
- `total_tokens`

### 14.3 Streaming limitation

For streamed replies the current implementation records that exact token usage is unavailable unless separately supplied through a compatible mechanism.

---

## 15. File Attachments and Multimodal Input

Pantheon supports two deliberately separate attachment paths: locally decoded text attachments and request-only multimodal attachments.

### 15.1 Common attachment rules

The application enforces:

- maximum 5 files per message
- duplicate attachment rejection
- attachments apply only to the next send
- attachment validation occurs before the network request is constructed

The attachment limits are intentionally conservative because the minimum verified hardware is a 500 MHz iBook G3 with 640 MB RAM.

### 15.2 Text-readable attachments

Text attachments retain the original implementation and resource budget:

- maximum 250 KB per individual text file
- maximum 250 KB combined text content per message

Supported families include plain text, RTF, Markdown/reStructuredText, HTML, CSV, JSON/JSONL, XML, YAML, TOML, INI/configuration/log/environment/property files, CSS/SCSS/Less, source code, shell/script files, SQL, GraphQL and Protocol Buffers definitions.

Pantheon also recognizes several common extensionless development files, including Dockerfile, Makefile, Procfile, Vagrantfile, Gemfile, Rakefile, Jenkinsfile, LICENSE, `.gitignore` and `.dockerignore`.

RTF is converted to plain text with `NSAttributedString`. Other text files are attempted using UTF-8, Unicode and Mac OS Roman. A control-character heuristic rejects content that does not appear to be usable text.

Text attachment contents are placed into the model-facing message between explicit begin/end markers containing the file number and filename. The visible transcript stores a concise attachment summary rather than dumping the complete file into the chat UI.

### 15.3 JPEG, PNG and PDF attachments

Pantheon 1.0 adds multimodal attachment support for:

- JPEG
- PNG
- PDF

The **combined original byte size of all JPEG/PNG/PDF attachments in one message is hard-limited to 4,194,304 bytes (4 MiB)**. This is an aggregate ceiling, not a per-file allowance.

The 4 MiB ceiling was selected as a conservative compromise between useful contemporary multimodal input and period-correct performance/memory discipline. Base64 encoding expands binary content by approximately one third, and the request must then pass through JSON serialization, HTTP request construction and TLS transmission on hardware as slow as the verified 500 MHz G3. Bounding the original binary payload prevents the multimodal feature from undermining the application's PowerPC performance target.

### 15.4 Validation and request lifetime

JPEG, PNG and PDF files are not trusted by filename extension alone. Pantheon validates the actual file signature before constructing the request and validates again at Send time so that replacing or modifying a selected file cannot bypass the checks.

For multimodal files Pantheon deliberately does **not** cache full binary data when the user merely selects the attachment. The selected path and lightweight metadata are retained only while the attachment is pending.

At Send time Pantheon revalidates the file and aggregate size, reads the bytes, constructs the request-only multimodal representation, base64-encodes it for the outbound API message, sends it through the existing network layer/wolfSSL path, and releases the request-only binary/base64 objects when the request completes, fails or is cancelled.

### 15.5 Privacy and persistence

Multimodal attachments are ephemeral request data.

Pantheon does not:

- copy JPEG, PNG or PDF files into its Application Support directory
- store their raw bytes in `conversations.plist`
- store their base64 representation in conversation history
- persist the original absolute source pathname after the request
- automatically resend a previous image or PDF on later conversation turns

The conversation retains only lightweight visible metadata such as the filename/type summary. If a later question genuinely requires the original image or document, the user reattaches it.

### 15.6 Provider/model compatibility

Pantheon constructs multimodal messages using the relevant OpenAI-compatible content structures. Actual support is ultimately controlled by the selected API provider and model.

An API may describe itself as OpenAI-compatible while implementing only a subset of the protocol. Pantheon therefore does not maintain a provider-capability database and does not attempt to infer every third-party service's feature set. Users are expected to consult their provider's documentation for supported input types and models.

The implementation has been functionally validated with Google Gemini for JPEG, PNG and PDF. All three completed successfully and responsively in testing.

The tested Locai Labs early-access configuration did not return reply text for a PDF request. Because its supplied early-access guide documents text Chat Completions/streaming but does not document multimodal input, this is treated as a provider/model capability boundary rather than a Pantheon transport defect.

### 15.7 Generated image output

Pantheon 1.0 also contains an OpenAI-compatible image-generation request path using the conventional `/images/generations` style endpoint and can decode/display returned base64 JPEG/PNG image data inline in the active conversation.

This output path is **implemented but not fully end-to-end validated against a live provider that supports the expected endpoint and response format**. Locai Labs did not support image generation during release testing, Google Gemini's native image-generation API does not use the same endpoint contract, and no working OpenAI API configuration was available for a final provider test.

Accordingly, Pantheon 1.0 documents generated-image output as an implemented, provider-dependent capability rather than a fully qualified release feature. Image upload/multimodal input is separately tested and verified.

Generated image bytes are session-only in v1.0. The conversation archive records a lightweight textual marker rather than persisting the generated binary image data.

---

## 16. External Knowledge

Pantheon contains a dedicated external-information subsystem designed to add current web information without sending the entire private conversation to a search provider.

### 16.1 User modes

External Knowledge supports:

- **Off**
- **On**
- **Ask First**

**Off** performs no external retrieval.

**On** allows Pantheon to plan and perform an external lookup when the request benefits from current information.

**Ask First** requires explicit user approval before the search provider is contacted.

### 16.2 Focused-query planning

Pantheon uses a compact AI-assisted planner to turn the current request and recent conversational context into one focused search phrase. This is particularly important for conversational corrections such as “You’re wrong, check again” where the latest sentence alone does not contain the underlying subject.

The planner is constrained to approximately:

- 60 output tokens
- temperature 0
- at most the most recent 8 messages

If planning fails, Pantheon retains a deterministic fallback query path.

Following release-candidate testing, **Ask First and On both use the focused-query planner once retrieval is authorised**. This restored contextual planning was required to make short correction/fact-check follow-ups reliably retain their subject.

### 16.3 No model-directed tool advertisement in v1.0

Pantheon contains parsing/continuation infrastructure for standard OpenAI-compatible tool-call structures, but the v1.0 release deliberately does **not advertise web-search tools to the selected model**.

The model-directed tool offer is disabled for release compatibility because providers differed in their handling of tool-bearing requests. External Knowledge therefore uses Pantheon’s explicit planner/retrieval path in v1.0.

This keeps search behaviour deterministic, preserves Ask First consent, and avoids making ordinary chat depend on optional provider-specific tool support.

### 16.4 Search providers

API-backed search providers supported by Pantheon are:

- Brave Search
- Exa
- Linkup
- Tavily

Separate provider credentials are stored through the Keychain layer.

### 16.5 Built-in fallbacks

When appropriate, Pantheon can use:

- Wikipedia through the MediaWiki API
- DuckDuckGo Instant Answer

These do not use the user's paid search-provider key.

### 16.6 Privacy boundary

A core design decision is that the search provider receives a **focused search query**, not the full AI conversation.

Retrieved material is normalized inside Pantheon and then supplied to the selected AI provider as bounded context. The transcript records when External Knowledge was used.

### 16.7 Fresh-evidence correction behaviour

Release-candidate testing exposed an anchoring failure in which a model could continue defending an earlier stale answer after a successful current-data lookup.

The final request assembly treats freshly retrieved evidence as primary factual evidence for the claims it supports. During an explicit current-data/correction turn, prior stale assistant conclusions are omitted from the correction request while the user’s topic/context is retained. The fresh External Knowledge block is placed immediately before the current user turn with an explicit instruction to correct conflicting earlier conclusions rather than defend them.

### 16.8 Ask First consent correction

The Ask First confirmation path uses Tiger/AppKit’s `NSAlertFirstButtonReturn` value for the Search button. An earlier release candidate compared against the obsolete `NSAlertDefaultReturn` value, causing consent to be recorded incorrectly. This was corrected before the 1.0 baseline.

### 16.9 Search result normalization

Results from different providers are normalized into a common internal structure containing:

- provider
- query
- context
- sources

External context is capped at 12,000 characters before being passed onward.

### 16.10 Wikipedia retrieval

The Wikipedia path supports:

- MediaWiki search
- direct title lookup
- redirects
- introductory plaintext extracts
- page URLs
- latest revision timestamp
- comparison-oriented multi-subject lookups
- an in-session page cache

The session cache is limited to 40 Wikipedia entries.


## 17. Conversation Persistence

Conversation history is stored in the user's Application Support area under a Pantheon-specific path as `conversations.plist`.

Despite the extension, the on-disk file is not a readable property list.

The save path is:

1. serialize the conversation array as a binary/property-list representation
2. encrypt the serialized bytes
3. write the encrypted bytes atomically to `conversations.plist`

On launch, the reverse operation is performed.

### 17.1 Incremental saving

Conversation state is not held until application termination.

Pantheon schedules saves during normal operation, including after exchanges and conversation changes, with application termination acting as a final safety-net save.

### 17.2 Restoring conversations

On startup Pantheon:

- reads the encrypted archive if present
- decrypts it
- deserializes the property list
- rebuilds mutable conversation/message objects
- identifies the most recently updated conversation
- restores it into the main UI

---

## 18. Local Conversation Encryption

`DataEncryptor` provides the local archive encryption layer. New archives use authenticated encryption; the former AES-CBC format is retained only as a backward-compatible migration reader.

### 18.1 Current cipher and authenticated format

New conversation archives use:

- AES-256
- GCM authenticated-encryption mode
- 256-bit key
- 96-bit / 12-byte nonce
- 128-bit / 16-byte authentication tag
- authenticated version/header data

The on-disk format is versioned and begins with a Pantheon encryption-format marker rather than relying on ciphertext shape alone. Conceptually the version-2 record is:

```text
[ "PENC" magic ][ version ][ 12-byte nonce ][ ciphertext ][ 16-byte GCM tag ]
```

AES-GCM provides confidentiality and integrity in one construction. Any change to authenticated header data, nonce, ciphertext or authentication tag causes decryption/authentication to fail instead of returning silently modified conversation data.

### 18.2 Randomness and key storage

The persistent 256-bit data-encryption key is stored in the macOS Keychain. Fresh per-encryption nonce material is generated for new archive writes. The implementation retains Tiger-compatible entropy handling rather than depending on APIs introduced after Mac OS X 10.4.

### 18.3 Legacy AES-CBC migration

Pantheon remains able to recognize and decrypt the pre-hardening archive format:

```text
[ 16-byte IV ][ AES-256-CBC ciphertext with PKCS#7 padding ]
```

That path exists solely so existing archives are not stranded. Once legacy data has been loaded and subsequently saved, Pantheon writes it in the current authenticated AES-256-GCM format. New encryption operations do not create CBC archives.

This allows the security format to improve without forcing users to discard existing local conversation history.

---

## 19. Keychain Storage

`KeychainManager` is a thin native wrapper over the Security.framework Keychain Services C API available on Tiger.

It supports:

- create secret
- update secret
- retrieve binary secret
- retrieve UTF-8 string secret
- existence check
- delete secret

Pantheon uses named Keychain services for distinct secret classes, including:

- AI API credentials
- search-provider API credentials
- local data-encryption key
- app-lock verifier

### 19.1 Suppression of system Keychain prompts

At startup Pantheon can disable Keychain Services' own UI prompts with `SecKeychainSetUserInteractionAllowed(false)`.

A locked or inaccessible Keychain can therefore be handled by Pantheon's own error flow instead of causing an unexpected system authorization panel.

---

## 20. Application Lock

Pantheon can require a password before the main conversation interface is exposed at launch.

### 20.1 Password storage model

The password itself is not stored. Current lock records are versioned and contain the parameters needed to verify a password without retaining the password text.

The version-2 record contains:

```text
4-byte application-lock format magic
1-byte format version
4-byte big-endian iteration count
16-byte random salt
32-byte PBKDF2-HMAC-SHA256 verifier
```

### 20.2 PBKDF2-HMAC-SHA256 verifier derivation

New app-lock records use the standard **PBKDF2-HMAC-SHA256** construction. The implementation uses wolfCrypt HMAC/SHA-256 primitives already present in the known-good statically linked wolfSSL build, so the hardening change does not require a special replacement wolfSSL library.

The implementation retains a constant-time verifier comparison and keeps the resulting verifier record in the macOS Keychain. The iteration count is encoded into the record so it is part of the format rather than an unstated compile-time assumption. The current work factor remains 50,000 iterations, chosen conservatively for the PowerPC/Tiger hardware range and verified as practical on the 500 MHz G3 lower-bound test machine.

### 20.3 Legacy app-lock migration

Version-1 lock records using the former custom salted, iterated SHA-1 construction remain recognizable for migration. After a correct password successfully verifies an old record, Pantheon creates and stores a new version-2 PBKDF2-HMAC-SHA256 record.

The SHA-1 construction is therefore retained only as a compatibility verifier for existing pre-hardening records; it is not used when creating new app-lock state.

### 20.4 Forgotten password handling

There is intentionally no password-recovery mechanism that bypasses the lock.

The lock window provides **Reset App…**, which warns that the operation is destructive.

The final reset flow is synchronous and fail-closed. It cancels any pending delayed conversation save, deletes the encrypted conversation archive, destroys the conversation AES-256-GCM master key, removes all configured AI/search credentials, clears in-memory conversation state, and removes the app-lock verifier **last**. If a required destructive operation fails, Pantheon remains locked and reports that the reset could not be completed.

This ordering closes a release-candidate race in which the old archive could be reloaded during startup before a delayed empty save occurred. Destroying the separate encryption key also provides cryptographic erasure of any surviving copy of the old encrypted archive.

---

## 21. Conversation Management

Pantheon provides persistent multi-conversation management within the native sidebar.

Capabilities include:

- new conversation
- open/switch conversation
- rename
- multi-selection
- delete with confirmation
- folders
- tags
- filters
- collapsible folder headings
- drag-and-drop organization
- status colors
- full-history search

### 21.1 Automatic titles

A newly created conversation can derive a title from its first meaningful message rather than remaining permanently untitled.

### 21.2 Search

Conversation search examines:

- conversation title
- message contents

Filtering is debounced so that a full history scan is not rerun for every keystroke on slower PowerPC systems.

### 21.3 Folders and tags

A conversation can store:

- one folder name
- multiple comma-separated tags

The filter popup is dynamically populated from the stored folder/tag data.

Search and folder/tag filtering work together.

### 21.4 Collapsible folders

Folder headings can be expanded or collapsed.

The collapsed-folder set is persisted in `NSUserDefaults`.

### 21.5 Drag-and-drop organization

The sidebar supports native `NSTableView` drag operations.

Dragging a conversation onto a folder row assigns it to that folder.

Reordering/drag behavior is deliberately restricted while search is active to avoid ambiguous movement inside a filtered subset.

---

## 22. Easy View Status

Pantheon implements a manual red/amber/green conversation status system referred to as **Easy View**.

Available states are:

- Red
- Amber
- Green
- None

The meaning is user-defined rather than algorithmically assigned.

Status can be applied to selected conversations and surfaced through sidebar status imagery. Folder-level status is also supported.

The network workflow additionally uses status changes to make completed background replies or errors visible when the user is viewing another conversation.

---

## 23. Native Message Bubbles

bubble text view subclasses `NSTextView` and paints message backgrounds itself.

### 23.1 Bubble visual construction

Bubbles include:

- rounded rectangle geometry implemented manually for Tiger
- vertical gradient shading
- border
- drop shadow
- top highlight
- different horizontal insets for user and assistant messages

The default user/assistant palette in the supplied code is:

- User: `#B5ECB7`
- Pantheon: `#7AD2ED`

### 23.2 Multi-paragraph bubble handling

The implementation does not assume that one custom text attribute range will survive AppKit paragraph processing as a single run.

It:

1. walks attributed-text runs
2. calculates the glyph rectangle for each run
3. merges adjacent runs belonging to the same message
4. stops merging at an untagged separator

This prevents multi-paragraph messages from drawing as several disconnected bubbles and prevents adjacent messages from accidentally merging.

### 23.3 Tiger scrolling workaround

The custom text view disables `NSClipView`'s copy-on-scroll optimization and observes bounds changes.

On scrolling it invalidates the visible viewport so custom bubble backgrounds are redrawn correctly instead of retaining stale pixels.

This is a platform-specific workaround for the behavior of Tiger's text/scrolling system.

---

## 24. Markdown Rendering

Pantheon contains a deliberately lightweight native Markdown renderer that produces `NSAttributedString` content without introducing a WebKit/HTML rendering dependency or a third-party CommonMark engine.

The final 1.0 renderer supports:

- H1 through H6 headings (`#` through `######`)
- bold (`**text**`)
- italic (`*text*`)
- strikethrough (`~~text~~`)
- inline code
- fenced code blocks
- optional fenced-code language labels
- unordered lists
- ordered lists
- one additional nested list level
- indented block quotes
- horizontal rules using `---`, `***` or `___`
- Markdown links

### 24.1 Fenced-code language labels

A fenced block may begin with a language identifier, for example:

```text
```objective-c
```

Pantheon recognizes and presents the language label while retaining a native fixed-pitch code presentation. This does not introduce full syntax highlighting.

### 24.2 Lists and block quotes

The renderer now supports one additional level of ordered or unordered list indentation. Nesting is intentionally bounded rather than recursive.

Block quotes are rendered with native indentation so quoted material is visually separated from ordinary paragraph text without requiring HTML.

### 24.3 Link safety

Only `http://` and `https://` Markdown link targets are converted into clickable native links.

Other schemes are left as literal text.

### 24.4 Fonts

The renderer favors:

- Verdana for normal text
- Verdana bold/italic variants for emphasis
- Monaco or system fixed-pitch font for code

### 24.5 Scope

The renderer remains intentionally smaller than CommonMark/GFM.

Pantheon 1.0 deliberately does **not** add:

- Markdown tables
- arbitrary-depth nesting
- embedded HTML rendering
- an HTML/WebKit renderer
- a large third-party Markdown framework
- full syntax highlighting

This keeps final-response formatting useful for contemporary AI output while preserving predictable CPU, memory and layout costs on Tiger-era PowerPC hardware.

---

## 25. Appearance and Readability

Preferences include controls for:

- user-message bubble colour
- assistant-message bubble colour
- chat font size
- Markdown on/off

Font size is constrained from 12 to 24 points.

Keyboard/menu actions can:

- increase font size
- decrease font size
- restore default font size

Changing appearance can replay the current conversation through the renderer so previously displayed messages adopt the new setting.

---

## 26. Accessibility

Pantheon contains explicit accessibility support beyond standard AppKit defaults.

Controls can receive:

- accessibility descriptions
- accessibility help text

The transcript posts accessibility value-change notifications when content changes.

The use of a simple two-pane layout, configurable high-visibility message colors, adjustable 12–24 pt text, native controls and native text also supports Tiger-era assistive technology more naturally than an embedded modern web application would.

---

## 27. Speech Output

Pantheon can read completed assistant responses aloud with `NSSpeechSynthesizer`.

Preferences support:

- automatic reading of completed responses
- installed system voice selection
- speech-rate selection

A **Stop Speech** control/menu action is available.

### 27.1 Tiger-specific rate implementation

The source notes that Tiger's public `NSSpeechSynthesizer` API does not expose the desired rate setter used on later systems.

Pantheon therefore applies the stored rate using the Speech Manager embedded command syntax:

```text
[[rate N]]
```

immediately before the text to be spoken.

---

## 28. Mac OS X Services Integration

Pantheon provides Services definitions for selected text.

The supplied Services plist declares:

- Send Selection to Pantheon
- Summarise with Pantheon
- Explain with Pantheon
- Rewrite with Pantheon

Internally, the service handler activates Pantheon, starts a fresh conversation and places the selected text in the message field.

The specialized services prepend an instruction such as:

- “Summarise the following text”
- “Explain the following text clearly”
- “Rewrite the following text while preserving its meaning”

The text is left in the composer for review rather than being silently transmitted.


---

## 29. Conversation Export

Pantheon can export the active conversation in three formats:

- Rich Text (`.rtf`)
- Plain Text (`.txt`)
- HTML (`.html`)

A native save panel is used.

### 29.1 Rich Text

RTF export uses an attributed transcript suitable for TextEdit and compatible word processors.

### 29.2 Plain Text

Plain-text export creates a conventional speaker/message transcript.

### 29.3 HTML

HTML export creates a self-contained browser-readable page and escapes message text for HTML output.

### 29.4 Security boundary

Exported documents are ordinary user files and are **not** protected by Pantheon's encrypted local conversation archive.

---

## 30. Built-in Offline Help

Pantheon includes its own native Help window.

The help system is built with AppKit rather than WebKit and stores its help content locally in the application source.

It contains searchable topics covering:

- quick start
- main window
- sending and streaming
- stopping responses
- conversations
- folders/tags/filters
- Easy View
- conversation search
- attachments
- models and connection
- External Knowledge
- export
- speech/appearance/Markdown
- always-on instructions
- app-lock/security
- Mac OS X Services
- keyboard shortcuts
- privacy/stored data
- troubleshooting

Because the content is local, the help system remains usable offline.

---

## 31. Important Keyboard Shortcuts

| Shortcut | Action |
|---|---|
| Return | Send from message field |
| Shift-Return | Insert newline |
| Command-Return | Send Message |
| Command-N | New Conversation |
| Command-F | Search Conversations |
| Command-Shift-R | Rename Conversation |
| Command-Backspace | Delete selected conversations |
| Command-E | Export Conversation |
| Command-, | Preferences |
| Command-= | Increase conversation text size |
| Command-- | Decrease conversation text size |
| Command-W | Close Window |
| Command-Q | Quit |

Standard Cocoa editing shortcuts operate on the current first responder.

---

## 32. Error and Status Handling

Pantheon translates low-level failures into user-facing states rather than exposing raw socket behavior.

Examples handled in the application include:

- missing API key
- rejected key / HTTP 401
- HTTP 429
- non-2xx API errors
- JSON parse failures
- missing reply content
- connection failure
- TLS handshake failure
- certificate/CA-load failure
- DNS or connect timeout
- streaming response with no returned text
- user cancellation
- attachment rejection
- conversation decrypt/read failure
- Keychain storage failure

The application also uses a visible thinking/progress indicator and can update it during external knowledge retrieval.

---

## 33. Performance-Oriented Tiger/PowerPC Design

Several implementation decisions are explicitly aimed at maintaining acceptable behavior on older PowerPC hardware.

### 33.1 Deferred startup work

Some startup work is deferred until after the basic application launch path so the interface can become available without unnecessarily blocking the initial run loop.

### 33.2 One active request

Only one network operation is allowed at a time, limiting concurrency overhead and simplifying ownership of the active socket on low-resource systems.

### 33.3 Stream batching

Network fragments are coalesced before UI delivery rather than causing a redraw for each token.

### 33.4 Plain streaming / final Markdown

Markdown is rendered once at the end instead of continuously during generation.

### 33.5 Debounced conversation search

History search waits briefly for typing to pause before recomputing results.

### 33.6 No browser engine

The chat UI and Help system are AppKit-native. No embedded modern browser engine is required for the core experience.

### 33.7 Old-style Objective-C

The project uses manual retain/release conventions, explicit ivars and Tiger-compatible Objective-C patterns rather than requiring modern runtime language facilities.

---

## 34. Privacy and Data Flow

A normal AI request can include:

- current conversation messages
- selected model
- global always-on instructions
- attached file text
- retrieved External Knowledge context

Search-provider requests are deliberately narrower: the search provider receives a focused query rather than the full conversation.

Local data is divided between:

### Keychain

Used for sensitive secrets such as:

- API credentials
- search-provider credentials
- conversation-encryption key
- app-lock verifier

### NSUserDefaults

Used for non-secret preferences such as:

- provider choice
- model preferences/cache
- font size
- bubble colors
- Markdown setting
- speech settings
- system prompt
- External Knowledge mode
- search-provider selection
- layout/folder state

### Encrypted Application Support archive

Used for persisted conversations and associated metadata.

---

## 35. End-to-End Chat Request Flow

A typical request follows this sequence:

1. User types a message.
2. Pantheon verifies that no other request is active.
3. The current conversation is established and its provider/model resolved.
4. Any pending text attachments are decoded locally and incorporated.
5. The visible user message is appended to the transcript/history.
6. A local prompt-token estimate is prepared.
7. External Knowledge mode is evaluated.
8. If required, Pantheon derives or confirms a focused search query.
9. The configured search provider or fallback source is queried.
10. Retrieved context is normalized and capped.
11. The Chat Completions request dictionary is assembled.
12. JSON compatibility layer serializes the request.
13. A background `NSThread` enters network layer.
14. BSD sockets connect to the endpoint.
15. wolfSSL performs modern TLS with certificate and hostname verification.
16. Pantheon sends an HTTP/1.1 POST.
17. For streaming replies, SSE data is incrementally parsed.
18. Small fragments are batched and moved to the main AppKit thread.
19. The user sees the reply grow in the transcript.
20. On completion, the plain live response is replaced with the final rendered form.
21. The assistant message and request metadata are stored with the conversation.
22. Conversation data is serialized, encrypted and saved locally.
23. Optional speech output reads the completed answer.

---

## 36. Tiger Compatibility Workarounds Evidenced in the Source

The source contains multiple concrete examples of engineering around APIs or behaviors unavailable or unreliable on Tiger.

| Constraint | Pantheon approach |
|---|---|
| Modern system TLS unavailable | Static wolfSSL PowerPC build |
| Aging system CA trust | Bundled `cacert.pem` by default, with explicit validated custom PEM selection for future renewal |
| Modern HTTP client unavailable/unsuitable | BSD sockets + local HTTP/1.1 implementation |
| Modern JSON frameworks unavailable | Local JSON parser/serializer |
| GCD unavailable | `NSThread`, locks and main-thread selectors |
| `SecRandomCopyBytes` unavailable | `/dev/random` |
| Modern authenticated storage API unavailable to target | wolfCrypt AES-GCM using the already bundled static wolfSSL library |
| Newer `NSString` integer helper unavailable | `strtoll()` |
| Modern rounded-rect convenience API unavailable | Manually constructed Bezier curves |
| Tiger text-view scroll redraw artifacts | Disable copy-on-scroll and force viewport redraw |
| Repeated Markdown rendering expensive | Plain live stream, single final render |
| Speech rate API limitation | Embedded Speech Manager rate command |
| NSAlert accessory editing unreliable in tested Tiger path | Dedicated sheet windows for rename/password UI |
| Nib application wiring intentionally avoided | Manual `NSApplication` bootstrap and UI construction |

---

## 37. Dependencies and Bundled Runtime Resources

### 37.1 Cocoa / Foundation

Used for:

- windows
- menus
- controls
- text system
- speech
- files
- property lists
- preferences
- threads
- locks

### 37.2 Security.framework

Used directly for Tiger-era Keychain Services.

### 37.3 wolfSSL / wolfCrypt 5.7.6

Built statically for 32-bit PowerPC and bundled into the application. wolfSSL supplies the modern TLS stack, while wolfCrypt primitives are also used for AES-GCM archive protection and the HMAC/SHA-256 operations underpinning PBKDF2 app-lock verification. The existing known-good static library remains usable; the security-hardening and multimodal updates do not require rebuilding wolfSSL.

Pantheon is intended for free, open-source distribution and is released under **GPL-2.0-or-later**. The About panel identifies David Robinson as the developer/copyright holder for Pantheon and identifies the application's GPL licence. wolfSSL/wolfCrypt retain their own copyright and licence notices.

The release distribution is expected to include the GNU GPL licence text, third-party notices, Pantheon's complete corresponding source, the wolfSSL 5.7.6 source/configuration used to produce the bundled static library, and the PowerPC build instructions/script needed to reproduce that dependency. The binary `.app` may remain the primary user-facing download, while the corresponding source is made available alongside the same release.

### 37.4 CA bundle

A bundled PEM trust bundle derived from curl’s published Mozilla CA extract is included for wolfSSL certificate verification as the secure default. Pantheon can additionally use an explicitly selected external PEM trust bundle when the user opts into that advanced setting.

---

## 38. Final Release Hardening and Release-State Changes

Immediately before the public-release baseline, the final security, longevity, multimodal and release-state changes were integrated into the application:

1. **Authenticated archives:** new local conversation data moved from unauthenticated AES-256-CBC to versioned AES-256-GCM, with the previous CBC representation retained only for migration.
2. **Standard password KDF:** new app-lock records moved from the former custom iterated SHA-1 verifier to PBKDF2-HMAC-SHA256, with automatic migration after successful verification of a legacy record.
3. **Renewable CA trust:** the bundled `cacert.pem` remains the default trust anchor, but power users may explicitly opt into a validated custom PEM bundle through Preferences. No automatic writable Application Support override is used.
4. **Multimodal input:** JPEG, PNG and PDF request support was added with a hard 4 MiB aggregate media ceiling, signature validation, request-only binary lifetime and no persistent storage of media bytes or original paths.
5. **First-run configuration:** Preferences now opens automatically on the first launch only; later launches proceed directly to chat.
6. **Release help and licensing:** built-in Help documents multimodal behaviour/provider dependency and includes third-party/licensing information. About identifies David Robinson as the developer and Pantheon as GPL-2.0-or-later software with wolfSSL attribution.
7. **Provider-neutral protocol expansion:** Anthropic was added as an OpenAI-compatible preset; the provider list was normalized to Anthropic, Google, Locai Labs, OpenAI and Custom; legacy Google/Custom provider names are migrated transparently.
8. **External Knowledge compatibility:** tool-call parsing infrastructure remains in the source, but model-directed web-search tool advertisement is disabled for v1.0. On and Ask First use Pantheon’s focused-query planner and explicit retrieval path.
9. **Expanded native Markdown:** headings now extend through H6 and the renderer adds strikethrough, fenced-code language labels, one nested list level and improved indented block quotes without introducing a heavyweight rendering engine.
10. **Destructive-reset completeness:** forgotten-password Reset App synchronously removes the encrypted archive, destroys its conversation-encryption master key, clears all AI/search credentials and in-memory conversation state, then removes the app-lock verifier last; failure leaves Pantheon locked.

These changes were deliberately designed around the existing known-good PowerPC `libwolfssl.a`; no wolfSSL rebuild was required for the final protocol/hardening implementation.

---

## 39. Technical Limitations and Deliberate Boundaries

These are not necessarily defects; most are explicit design boundaries of the current implementation.

1. **PowerPC/Tiger first.** The code intentionally prioritizes Tiger compatibility over modern Objective-C/macOS APIs.
2. **One request at a time.** Chat requests and model discovery are serialized.
3. **OpenAI-compatible Chat Completions contract.** Pantheon implements a broad practical common denominator, but individual providers/models may implement only part of the protocol. Unsupported multimodal/tool features may therefore be rejected even when ordinary chat works.
4. **Streaming parser shape.** Streaming text is expected under `choices[0].delta.content`. Provider-specific streaming extensions outside the supported OpenAI-compatible shapes are not automatically understood.
5. **HTTP/1.1.** The custom client does not implement HTTP/2.
6. **CA trust remains externally time-dependent.** The bundled CA file may eventually age, but Pantheon now supports an explicitly selected custom PEM trust bundle so certificate-store renewal does not require recompiling the application.
7. **Markdown is a bounded subset.** H1-H6, emphasis, strikethrough, code, links, lists/nested lists, block quotes and rules are supported, but tables, arbitrary nesting, HTML rendering and full CommonMark/GFM compliance are deliberately excluded.
8. **Multimodal support is protocol-dependent.** Pantheon can construct JPEG, PNG and PDF multimodal requests, but the selected provider/model must implement the corresponding OpenAI-compatible content structures.
9. **Attachment ceilings are deliberate.** Up to five attachments may be selected, text-readable content is limited to 250 KB combined, and JPEG/PNG/PDF content is limited to 4 MiB combined. These ceilings protect responsiveness and memory use on period-correct PowerPC systems.
10. **Streaming token usage.** Exact usage is not currently available from the normal streamed completion path.
11. **Legacy crypto readers remain for migration.** Pre-hardening AES-CBC conversation archives and version-1 SHA-1 app-lock records can still be read/verified solely so they can migrate to AES-256-GCM and PBKDF2-HMAC-SHA256 respectively.
12. **PBKDF2 is CPU-hard, not memory-hard.** The app-lock now uses a standard KDF, but PBKDF2 is not a memory-hard construction such as Argon2. Its work factor is intentionally constrained by the oldest supported PowerPC hardware.
13. **Export leaves the encrypted boundary.** RTF/TXT/HTML exports are ordinary files.
14. **External Knowledge is intentionally bounded.** Retrieved context is truncated at 12,000 characters and v1.0 does not advertise model-directed web-search tools; retrieval follows Pantheon’s explicit planner/search path.
15. **No recovery bypass for app-lock.** Reset is destructive by design.
16. **Generated-image output is not fully provider-qualified.** The OpenAI-compatible image-generation/display path is implemented, but no release-test provider was available that matched its expected endpoint/response format. Image input is independently tested.
17. **Anthropic preset is best-effort until credentialed testing.** The preset uses Anthropic's OpenAI-compatible endpoint, but no Anthropic API key was available during the implementation pass, so release testing must confirm the exact supported subset.

---

## 40. Release Identity, About and Open-Source Distribution

Pantheon 1.0 is intended to be distributed at no charge as open-source software.

The final About presentation identifies:

- **Pantheon**
- **Developed by David Robinson**
- **Copyright © 2026 David Robinson**
- **Licensed under the GNU General Public License v2.0 or later**
- wolfSSL / wolfCrypt attribution

Open source does not remove copyright ownership. Copyright identifies the rightsholder for Pantheon's original code; the GPL grants users the rights to use, inspect, modify and redistribute that copyrighted work under the licence terms.

wolfSSL/wolfCrypt remain separately copyrighted by their respective authors/rightsholders. Pantheon does not claim ownership of those components.

For binary distribution, the `.app` can be the primary download for ordinary users. The release should at the same time make the matching corresponding source available and include the applicable GPL text and third-party notices. A public source repository such as GitHub is suitable for source, build instructions and release history, while retro-software archives may separately mirror the ready-to-run `.app`.

The intended release model is therefore:

- ready-to-run `Pantheon.app`
- matching Pantheon source for the same release
- GPL licence text
- third-party notices
- wolfSSL 5.7.6 source/build configuration corresponding to the bundled library
- PowerPC/Tiger build instructions

---

## 41. Final Verification Status

The implementation described in this document is the final Pantheon 1.0 release baseline.

Validated during the final development/test cycle:

- ordinary OpenAI-compatible streamed chat
- Google Gemini chat through the OpenAI-compatible endpoint
- JPEG input
- PNG input
- PDF input with Google Gemini
- five-file attachment handling and the final 4 MiB aggregate binary ceiling
- request-only binary/media lifetime with no media bytes or source paths persisted in the conversation archive
- conversation creation, switching, renaming, deletion, search, folders, tags, filters, drag/drop organization and Easy View status
- native Markdown rendering and text-size controls
- External Knowledge Off / On / Ask First
- Ask First consent, focused-query planning and stale-answer correction behaviour
- app-lock creation, launch lock and destructive Reset App
- destructive reset persistence across a subsequent quit/relaunch
- RC10 sidebar minimum-width and attachment Remove-button sizing fixes
- image upload/multimodal input on period PowerPC hardware
- Mac OS X 10.4.11 Tiger operation on a 500 MHz iBook G3 with 640 MB RAM
- PowerBook/iBook G4 testing across multiple configurations
- Power Mac G5 development/test operation
- operation on the community PowerPC build of Mac OS X 10.6 Snow Leopard on the tested iBook G4

Implemented but not fully end-to-end provider-qualified for v1.0:

- OpenAI-compatible generated-image output/display path
- Anthropic preset with a credentialed live API account

These are documented as provider-compatibility/verification boundaries rather than silently presented as fully tested capabilities.


## 42. Source Areas Reviewed

The release review covered the complete functional source areas relevant to the documented baseline:

### Application/security

- application-lock manager
- authenticated conversation encryptor/migration layer
- Keychain wrapper
- destructive-reset path

### AI/network/data

- PowerPC HTTP/TLS network layer
- local JSON parser/serializer
- External Knowledge/search-provider adapters
- streaming response parser and request assembly

### UI/rendering

- main application delegate/controller
- chat bubble text view
- Markdown renderer
- search field/background helpers
- attachment controls and sidebar split-view sizing

### Bootstrap/integration/resources

- application bootstrap
- Services declarations
- AppleScript resources
- wolfSSL Tiger build script
- bundled CA certificate store
- statically linked PowerPC wolfSSL library
- Xcode project/release metadata

The public repository retains the actual implementation filenames required by the Xcode project. This document intentionally uses public-facing component descriptions rather than historical internal code prefixes.


## 43. Summary

Pantheon is a native Cocoa AI client whose principal technical achievement is not simply its chat interface, but the compatibility stack that allows that interface to operate on Mac OS X 10.4 Tiger-era PowerPC hardware against contemporary HTTPS AI services.

The supplied implementation provides, in one application:

- Anthropic, Google, Locai Labs, OpenAI and Custom providers through a capability-permissive OpenAI-compatible protocol layer
- automatic first-launch Preferences presentation with normal chat startup thereafter
- dynamic model discovery and per-conversation model retention
- a custom PowerPC HTTPS client using statically linked wolfSSL
- TLS peer and hostname verification with SNI, a bundled default CA store and explicit user-selected custom PEM trust support
- TLS 1.3-capable wolfSSL build configuration
- manually implemented HTTP/1.1 and chunked-response processing
- live SSE response streaming with cancellation
- PowerPC-conscious UI batching
- a local JSON implementation
- focused external web knowledge with multiple search providers/fallbacks using the explicit planner/search path and Ask First consent
- text-readable attachments plus request-only JPEG, PNG and PDF multimodal input with a hard 4 MiB aggregate media ceiling
- an OpenAI-compatible generated-image output/display path, implemented but explicitly documented as not fully provider-qualified in v1.0
- persistent multi-conversation history
- folders, tags, filters, search, drag/drop organization and Easy View status
- authenticated AES-256-GCM local conversation storage with transparent legacy CBC migration
- Keychain-backed credentials and encryption key storage
- launch-time app locking using PBKDF2-HMAC-SHA256 with legacy verifier migration
- expanded native Markdown rendering (H1-H6, emphasis, strikethrough, code/language labels, bounded nested lists, block quotes, rules and safe links)
- custom Tiger-compatible chat bubbles
- configurable accessibility/readability options
- native speech synthesis
- Mac OS X Services integration
- RTF, text and HTML export
- searchable offline native Help, including multimodal/provider guidance and third-party licensing information

Taken as a whole, the codebase functions as a compatibility bridge between a 2005-era native Cocoa environment and modern AI/TLS infrastructure while continuing to behave like a native Tiger application.

The Pantheon 1.0 **implementation baseline documented here is locked**. It includes the final provider-neutral protocol pass, multimodal input, the implemented-but-unqualified generated-image output path, focused External Knowledge with Ask First consent, authenticated conversation storage, the fail-closed destructive reset, expanded Markdown, first-run setup, final UI sizing fixes and release/licensing work. The release candidate has been regression-tested across the documented PowerPC systems, including the 500 MHz iBook G3. Remaining release work is packaging/publication and any optional provider-specific validation that becomes possible after v1.0.
