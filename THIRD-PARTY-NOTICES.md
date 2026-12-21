# Third-Party Notices

Pantheon contains or links against third-party material. Those components remain subject to their own copyright and licence terms.

## wolfSSL / wolfCrypt 5.7.6

Pantheon links statically against wolfSSL / wolfCrypt version 5.7.6 as a Universal `ppc + i386` archive.

Copyright is held by wolfSSL Inc. and contributors.

The open-source wolfSSL 5.7.6 release used by Pantheon is distributed under the GNU General Public License, version 2. The existing GitHub repository retains the GPLv2 text under `Source Files/ThirdParty/Licenses/`. Pantheon itself is distributed under GPL-2.0-or-later.

Corresponding wolfSSL source is retained in the existing repository at:

`Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`

Earlier wolfSSL build snapshots and the 1.1 Universal qualification evidence (logs, header and option diffs, round-trip archives) were removed from the source tree in 2.0; they remain in the repository history at the Pantheon 1.1 commit (`cdd94ef`), under `Source Files/ThirdParty/wolfssl/Testing/`.

## CA certificate bundle (`cacert.pem`)

Pantheon includes a CA certificate bundle at:

`Source Files/ThirdParty/Resources/cacert.pem`

The bundled file was derived from the Mozilla CA certificate store using curl's published CA extract. The existing GitHub repository retains the Mozilla Public License 2.0 notice/licence under `Source Files/ThirdParty/Licenses/`.

When applying this 1.1 payload to the existing repository, retain the corresponding-source archive and licence files already present there.
