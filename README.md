# Pantheon

Pantheon is a native multi-provider AI chat client for classic Macs running Mac OS X 10.4 Tiger and later PowerPC/Intel-era releases.

It is written in Objective-C/AppKit and is intentionally built without WebKit, Electron, JavaScript runtimes, Grand Central Dispatch or other modern dependencies. Networking uses BSD sockets and wolfSSL.

## Release

Current release: **Pantheon 2.1**

Pantheon 2.1 fixes Anthropic's model list and adds an optional Anthropic Workspace ID. The model is always your choice, provider errors are shown in the provider's own words, and Preferences changes nothing until you click Save. It also asks before sending a saved API key to a different server. See `CHANGELOG.md`.

Pantheon 2.0 adds optional local AI through Minerva (found on the network with Bonjour), Edit and Resend, Regenerate, long-conversation help, reasoning levels, and token and cost totals. It was built with Xcode 3.1.4 and tested by the owner on a Power Mac G5 and on a second Mac with Minerva shared over the network.

Pantheon 1.1 is a 32-bit Universal application (`ppc + i386`) built with Xcode 3.1.4 against the Mac OS X 10.4u SDK with a Mac OS X 10.4 deployment target. The Release Universal build has been runtime-qualified on both Intel Leopard and a PowerPC G5, where it behaved exactly as the prior PowerPC-only build. Pantheon 1.0 also established the PowerPC/Tiger runtime baseline across G3, G4 and G5 systems, including a 500 MHz iBook G3 with 640 MB RAM on Mac OS X 10.4.11 Tiger.

## Providers

Pantheon includes presets for:

- Anthropic
- Google
- Locai Labs
- OpenAI
- Custom OpenAI-compatible endpoints
- Minerva, the optional local AI (2.0; a separate app for Mac OS X 10.5 or later on a Power Mac G5 or Core 2 Duo Mac)

Actual features vary by provider and model.

Custom endpoints may use HTTPS or trusted-LAN HTTP. The Custom API key is optional: when left blank Pantheon sends no `Authorization` header, allowing unauthenticated OpenAI-compatible LAN/local servers where the endpoint permits it.

## Features

- Native Cocoa chat interface for Mac OS X 10.4+
- Universal `ppc + i386` application binary
- Streaming Chat Completions
- Multiple conversations, folders, tags and search
- External Knowledge modes: Off, Ask First and On
- JPEG, PNG and PDF multimodal attachments where supported by the provider/model
- OpenAI-compatible generated-image output/display path
- Finder drag-and-drop attachments
- Markdown rendering including headings, emphasis, strikethrough, code, lists, blockquotes, horizontal rules and links
- Speech and Services integration
- Encrypted local conversation storage
- Application lock with destructive Reset App
- Keychain-backed API credentials
- Custom CA certificate support
- Native BSD-socket networking with wolfSSL HTTPS
- Trusted-LAN plain HTTP for Custom OpenAI-compatible endpoints
- Dynamic `/models` discovery
- Edit and Resend, and Regenerate (2.0)
- Continue a long conversation from a summary (2.0)
- Reasoning level per model, sent only when chosen (2.0)
- Token totals, and costs from prices you enter (2.0)

## Building

See `BUILDING.md`.

## Privacy

API keys are stored through the macOS Keychain rather than in the project source. Conversations are stored locally. Binary multimodal attachments are request-only and are not automatically copied into Pantheon's conversation archive.

Never commit personal API keys, Keychain exports, conversation archives or Application Support data to this repository.

## Licence

Pantheon is released under GNU GPL version 2 or, at your option, any later version. See `LICENSE` in the existing repository.

Pantheon uses third-party components with their own copyright and licence terms. See `THIRD-PARTY-NOTICES.md`.
