# Building Pantheon 1.0

## Known development configuration

- PowerPC Mac
- Xcode 3.1.4
- Mac OS X 10.4u SDK
- Deployment target: Mac OS X 10.4
- Objective-C / AppKit
- GCC 4.0

The checked-in Xcode project contains the Pantheon source and the PowerPC static wolfSSL library used by the tested build.

## wolfSSL

Pantheon 1.0 uses **wolfSSL 5.7.6**.

The build script used for the PowerPC/Tiger library is:

`Source Files/ThirdParty/Documentation/build-wolfssl-tiger.sh`

It expects the official upstream archive named:

`wolfssl-5.7.6-stable.tar.gz`

The configuration used by the script includes static linking, TLS 1.3, SNI, ECC, AES-GCM, alternate certificate chains and SP math, with Tiger/PowerPC compiler flags.

### Important source-distribution note

The project snapshot originally supplied for this repository contains wolfSSL headers and `libwolfssl.a`, but not the complete upstream wolfSSL 5.7.6 source archive. If you distribute the Pantheon binary using the GPL-licensed wolfSSL build, include the exact corresponding wolfSSL 5.7.6 source used to make the library (or otherwise satisfy the GPL's corresponding-source requirements).

For the cleanest release, place the unmodified official archive alongside the build script or publish it as an accompanying source asset for the same release.

Upstream tag: `v5.7.6-stable` in the wolfSSL/wolfssl GitHub repository.

## Build

1. Open `Pantheon.xcodeproj` in Xcode 3.1.4.
2. Confirm the active SDK is Mac OS X 10.4u and architecture is PowerPC.
3. Clean all targets.
4. Build the application.

No API credentials are required to compile Pantheon. Credentials are entered by the end user at runtime and stored using the Keychain.

### wolfSSL source archive

The complete wolfSSL 5.7.6 upstream source archive is included at:

`Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`

This matches the 5.7.6 version identified by the bundled wolfSSL headers and
the Tiger build configuration.
