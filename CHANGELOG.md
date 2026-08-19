# Changelog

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
