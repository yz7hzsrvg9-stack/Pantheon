# Pantheon 1.0 Release Checklist

Before making the GitHub repository/release public:

- [x] Test the exact final build across the intended PowerPC/Mac OS X machine range, including a 500 MHz iBook G3 on Tiger.
- [x] Confirm `Info.plist` reports version 1.0.
- [x] Confirm no API keys, Keychain exports or personal conversation data are present.
- [x] Confirm `build/`, `.DS_Store` and Xcode per-user files are absent.
- [x] Include the exact corresponding wolfSSL 5.7.6 source used for `libwolfssl.a` with the release/source distribution.
- [x] Confirm the provenance of `cacert.pem` and retain the Mozilla/MPL 2.0 notice/licence.
- [ ] Create GitHub tag `v1.0` from the exact source revision used to build the public binary.
- [ ] Attach the compiled Pantheon application archive to the GitHub Release.
- [ ] Keep the source repository and release binary available together.

- [x] Corresponding wolfSSL 5.7.6 source archive included (`Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`).
