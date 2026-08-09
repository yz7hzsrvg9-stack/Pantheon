# Pantheon

Pantheon is a native multi-provider AI chat client for PowerPC Macs running Mac OS X 10.4 Tiger and later PowerPC-era releases.

![Pantheon 1.0 running on a 500 MHz iBook G3 with Mac OS X 10.4.11 Tiger](Screenshots/Pantheon-iBook-G3-Tiger.png)

*Pantheon 1.0 running natively on a 500 MHz iBook G3 with 640 MB RAM under Mac OS X 10.4.11 Tiger. The screenshot shows conversation folders/search, External Knowledge, an attached technical document and Gemini response rendering.*

It is written in Objective-C/AppKit and is intentionally built without WebKit, Electron, JavaScript runtimes, Grand Central Dispatch, or other modern dependencies. Networking uses BSD sockets and wolfSSL.

## Release

Current release: **Pantheon 1.0**

Pantheon 1.0 was developed with Xcode 3.1.4 using the Mac OS X 10.4u SDK/Tiger deployment target. The final release candidate was tested across G3, G4 and G5 PowerPC Macs; the lowest verified system is a 500 MHz iBook G3 with 640 MB RAM running Mac OS X 10.4.11 Tiger.

## Providers

Pantheon includes presets for:

- Anthropic
- Google
- Locai Labs
- OpenAI
- Custom OpenAI-compatible endpoints

Actual features vary by provider and model.

## Features

- Native Cocoa chat interface for PowerPC Mac OS X
- Streaming chat completions
- Multiple conversations, folders, tags and search
- External Knowledge modes: Off, Ask First and On
- JPEG, PNG and PDF multimodal attachments where supported by the provider/model (tested; 4 MiB aggregate binary ceiling)
- OpenAI-compatible generated-image output/display path (implemented, but not fully provider-qualified for v1.0)
- Finder drag-and-drop attachments
- Markdown rendering including headings, emphasis, strikethrough, code, lists, blockquotes, horizontal rules and links
- Speech and Services integration
- Encrypted local conversation storage
- Application lock with destructive Reset App that removes the encrypted archive, conversation-encryption key and stored credentials
- Keychain-backed API credentials
- Custom CA certificate support
- Native PowerPC/Tiger networking using wolfSSL

## Building

See [BUILDING.md](BUILDING.md).

## Privacy

API keys are stored through the macOS Keychain rather than in the project source. Conversations are stored locally. Binary multimodal attachments are request-only and are not automatically copied into Pantheon's conversation archive.

Never commit personal API keys, Keychain exports, conversation archives or Application Support data to this repository.

## Licence

Pantheon is released under **GNU GPL version 2 or (at your option) any later version**. See [LICENSE](LICENSE).

Pantheon uses third-party components with their own copyright and licence terms. See [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md).
