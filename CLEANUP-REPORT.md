# Pantheon 1.1 cleanup report

Prepared from the supplied Pantheon development tree on 19 August 2026. The cleanup was performed on a copy; the uploaded original was not altered.

## Removed

- `build/` — Xcode Debug/Release products and indexes; fully regenerable and should not be source-controlled.
- every `.DS_Store` — Finder metadata.
- Xcode per-user state (`*.pbxuser`, `*.mode1v3`, `*.perspectivev3`, `xcuserdata`) — machine/user-specific IDE state containing local paths.
- `Source Files/ThirdParty/wolfssl/Testing/Pantheon-Tiger-wolfSSL/build/` — approximately 122 MB of configured upstream source, object/build output and install staging. The useful qualification logs, exact libraries, round-trip slices, header snapshots and comparison records were retained. The existing GitHub repository already holds the corresponding wolfSSL 5.7.6 source archive and that archive must remain.
- `version.plist` — unused Xcode template metadata (`DevToolsWizardTemplates`); not referenced by `Pantheon.xcodeproj`.
- `PantheonServices-InfoPlist-Additions.plist` — unused duplicate fragment; the actual Services declarations are already in `Info.plist`.
- ZIP-generated `__MACOSX` metadata — not carried into the cleaned archive.

## Sanitised

- historical build-log paths containing the local username were normalised to `/Users/<user>/...`; technical build evidence was otherwise retained.
- `build-wolfssl-tiger.sh` now uses `${HOME}/Desktop` rather than a hard-coded `/Users/user/Desktop` path.

## Updated for Pantheon 1.1

- `Info.plist`: `CFBundleShortVersionString` and `CFBundleVersion` set to `1.1`.
- `GB1AppDelegate.m`: two behavioural help strings were made version-neutral instead of saying “Pantheon 1.0”. No functional logic was changed by this cleanup edit.
- `CHANGELOG.md`: added the 1.1 Universal/Tiger and local-endpoint update while preserving the existing 1.0 history.
- `README.md`, `BUILDING.md`, `RELEASE-CHECKLIST.md`, `THIRD-PARTY-NOTICES.md` and `.gitignore`: prepared for the 1.1 GitHub update.
- `Source Files/ThirdParty/Documentation/Pantheon-1.1-wolfSSL-Universal-Provenance.md`: records the qualified Universal wolfSSL artefacts and hashes.

## Deliberately retained

The following were not deleted because they may be intentional source/provenance rather than disposable build output:

- all three wolfSSL `Testing/` provenance snapshots, except the disposable `Pantheon-Tiger-wolfSSL/build/` subtree;
- pre-Universal and before-Tiger-Universal libraries/header snapshots;
- `Source Files/Script/`, although the current Xcode project does not reference those files;
- `Source Files/Artwork/`, although the build currently references the UI copy of the application icon;
- both `main.m` files because the Xcode project still contains both file references even though only `Source Files/UI/main.m` is in the Sources build phase. Removing/merging those is source-structure refactoring, not repository housekeeping.

## Existing GitHub assets to retain

This cleaned tree is intended to be applied to the existing Pantheon repository. Do not delete repository-only assets that were not present in the supplied development ZIP, especially:

- `Screenshots/`;
- `Pantheon_Tiger_Technical_Capability_Reference_LOCKED.md` (the historical Pantheon 1.0 reference);
- `Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`;
- `Source Files/ThirdParty/Licenses/MPL-2.0.txt` and other licence/compliance files.

## Final binary note

The Universal Release was subsequently runtime-smoked successfully on Intel Leopard and on a PowerPC G5. The PowerPC G5 behaviour matched the prior PowerPC-only build.
