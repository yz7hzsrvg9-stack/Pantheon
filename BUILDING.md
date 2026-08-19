# Building Pantheon 1.1

## Qualified development configuration

- Mac OS X 10.5.8 Leopard development host
- Xcode 3.1.4
- GCC 4.0
- Mac OS X 10.4u SDK
- Deployment target: Mac OS X 10.4
- Objective-C / AppKit
- Release architectures: `ppc + i386`

The checked-in Xcode project contains the Pantheon source and a static Universal wolfSSL 5.7.6 library.

## Xcode build

1. Open `Pantheon.xcodeproj` in Xcode 3.1.4.
2. Confirm the SDK is Mac OS X 10.4u and deployment target is 10.4.
3. For Release, confirm architectures are `ppc` and `i386` and `ONLY_ACTIVE_ARCH = NO`.
4. Clean all targets.
5. Build the application.
6. Verify the Release executable is a Universal `ppc + i386` binary before distribution.

Debug configurations may build only the active architecture for development convenience.

No API credentials are required to compile Pantheon. Credentials are entered at runtime and stored using the Keychain. Custom endpoints may operate without a key when the server permits unauthenticated access.

## wolfSSL 5.7.6

The production archive is:

`Source Files/ThirdParty/Lib/libwolfssl.a`

Pantheon 1.1 qualified Universal archive SHA-256:

`641382fe3ac1421bafd8f8131d510b0a51447d6779502f5fe74b8cfff1fd1dc0`

The qualified Tiger-SDK i386 slice SHA-256 is:

`393bdfe4d031b53e6324995030c22069082b72cb79deb40989501b8cdacf2158`

The PowerPC slice is the previously qualified Tiger-compatible Pantheon wolfSSL build. Architecture-specific generated wolfSSL options are retained as `options-ppc.h` and `options-i386.h`, selected by the checked-in wrapper `options.h`.

Detailed build/qualification evidence is retained under:

`Source Files/ThirdParty/wolfssl/Testing/`

The disposable configured wolfSSL working tree and install stage are deliberately not committed.

## Corresponding wolfSSL source

The existing GitHub repository contains the complete wolfSSL 5.7.6 corresponding-source archive at:

`Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`

**Retain that archive when applying the Pantheon 1.1 update.** It is intentionally not duplicated in this cleaned development-tree payload.
