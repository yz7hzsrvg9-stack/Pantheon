# Third-Party Notices

Pantheon contains or links against third-party material. Those components remain subject to their own copyright and licence terms.

## wolfSSL / wolfCrypt 5.7.6

Pantheon 1.0 links statically against wolfSSL / wolfCrypt version 5.7.6.

Copyright is held by wolfSSL Inc. and contributors.

The open-source wolfSSL 5.7.6 release used by Pantheon is distributed under the GNU General Public License, version 2. A copy of the GPLv2 text is included at:

`Source Files/ThirdParty/Licenses/wolfSSL-GPL-2.0.txt`

Pantheon itself is distributed under GPL-2.0-or-later, so recipients may exercise Pantheon's licence under GPLv2 when combined with this GPLv2 wolfSSL build.

The Tiger/PowerPC build configuration used for Pantheon is preserved in:

`Source Files/ThirdParty/Documentation/build-wolfssl-tiger.sh`

**Corresponding source:** the repository includes the complete wolfSSL 5.7.6
upstream source archive corresponding to the bundled PowerPC static library at:

`Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`


## CA certificate bundle (`cacert.pem`)

Pantheon includes a CA certificate bundle at:

`Source Files/ThirdParty/Resources/cacert.pem`

The bundled file was derived from the Mozilla CA certificate store using
curl's published CA extract from `https://curl.se/ca/cacert.pem`. A PEM-only
copy was produced by extracting the `BEGIN CERTIFICATE` / `END CERTIFICATE`
blocks and was subsequently bundled with Pantheon.

Mozilla CA certificate data remains subject to the applicable Mozilla terms.
A copy of the Mozilla Public License 2.0 is included at:

`Source Files/ThirdParty/Licenses/MPL-2.0.txt`

## Corresponding wolfSSL source

The repository includes the exact wolfSSL 5.7.6 source archive used as the
corresponding upstream source for the bundled PowerPC static wolfSSL build:

`Source Files/ThirdParty/wolfSSL/wolfssl-5.7.6-release.tar.gz`

The included Tiger build script and bundled headers/static library document
the configuration used by Pantheon.
