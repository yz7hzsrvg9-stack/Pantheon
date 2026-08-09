# Changelog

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
