# Pantheon 1.1 Release Checklist

Before publishing the GitHub update/release:

- [x] Confirm `Info.plist` reports version 1.1.
- [ ] Clean and build Release with the Mac OS X 10.4u SDK / 10.4 deployment target.
- [x] Confirm the Release application executable is Universal `ppc + i386`.
- [x] Confirm the bundled `libwolfssl.a` is Universal `ppc + i386` and matches the qualified archive hash.
- [x] Runtime-smoke the Release Universal build on Intel Leopard.
- [x] Runtime-smoke the Universal Release build on PowerPC G5; behaviour matched the prior PowerPC-only build.
- [x] Verify unauthenticated Custom `/models` discovery over trusted-LAN HTTP.
- [x] Verify a normal Custom Chat Completions request over trusted-LAN HTTP.
- [ ] Confirm a normal HTTPS cloud-provider request still succeeds in the exact final 1.1 build.
- [x] Confirm no API keys, Keychain exports or personal conversation data are present.
- [x] Confirm `build/`, `.DS_Store` and Xcode per-user state are absent from the source payload.
- [x] Retain the exact corresponding wolfSSL 5.7.6 source archive already present in the GitHub repository.
- [x] Retain the Mozilla/MPL 2.0 CA-bundle notice/licence already present in the GitHub repository.
- [ ] Update `SOURCE-SHA256SUMS.txt` from the exact source revision being published.
- [ ] Create GitHub tag `v1.1` from the exact source revision used to build the public binary.
- [ ] Attach the exact tested Pantheon 1.1 application archive to the GitHub Release.
- [ ] Keep the source repository and release binary available together.
