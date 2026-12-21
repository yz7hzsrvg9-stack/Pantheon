# Pantheon 1.1 wolfSSL Universal provenance

Pantheon 1.1 uses wolfSSL 5.7.6 as a statically linked 32-bit Universal archive (`ppc + i386`).

## Qualified artefacts

- Production Universal archive: `Source Files/ThirdParty/Lib/libwolfssl.a`
- Universal archive SHA-256: `641382fe3ac1421bafd8f8131d510b0a51447d6779502f5fe74b8cfff1fd1dc0`
- Tiger-SDK i386 slice SHA-256: `393bdfe4d031b53e6324995030c22069082b72cb79deb40989501b8cdacf2158`
- Original qualified PowerPC slice SHA-256: `7c9fa8b03e1439db0729ed4cf5a954692edd14a32afcb6f9624ee2fcde27bfbf`

## i386 qualification build

The i386 slice was compiled on Mac OS X 10.5.8 with Xcode 3.1.4 / Apple GCC 4.0 while explicitly compiling and linking against `/Developer/SDKs/MacOSX10.4u.sdk` with a deployment target of Mac OS X 10.4. The retained build log records the exact configure/build environment and result.

The i386 library was checked for `$UNIX2003` dependencies and the retained `unix2003-symbols.txt` result is empty.

## Universal assembly and headers

The qualified PowerPC and i386 archives were combined with `lipo`. Each slice was then extracted again and compared to the input archive to confirm byte-exact round-trip preservation.

Generated wolfSSL configuration differs by architecture. The production header set therefore contains:

- `options-ppc.h`
- `options-i386.h`
- a wrapper `options.h` that selects the correct generated configuration at compile time

All other installed wolfSSL headers were compared across the two qualified builds; the retained header-diff result records no differences outside the architecture-specific options header.

## Runtime qualification

The Universal Release build was runtime-smoked successfully on both Intel Leopard and a PowerPC G5. The PowerPC G5 behaviour matched the prior qualified PowerPC-only Pantheon build.

## Retained evidence

`Source Files/ThirdParty/wolfssl/Testing/` held the useful qualification artefacts, logs, header snapshots, pre-Universal snapshot and before-Tiger-Universal snapshot. It was removed from the source tree in Pantheon 2.0 and remains in the repository history at the Pantheon 1.1 commit (`cdd94ef`). Disposable configured source/build/install working directories are intentionally excluded from source control.

The existing GitHub repository's `wolfssl-5.7.6-release.tar.gz` remains the corresponding upstream source and must be retained for distribution.
