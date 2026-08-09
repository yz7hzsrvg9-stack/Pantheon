#!/bin/sh

set -e

DESKTOP="/Users/user/Desktop"
ARCHIVE="$DESKTOP/wolfssl-5.7.6-stable.tar.gz"
WORK="$DESKTOP/wolfssl-tiger-build"
SRC="$WORK/src"
STAGE="$WORK/stage"
LOG="$WORK/build.log"

rm -rf "$WORK"
mkdir -p "$SRC" "$STAGE"

exec > "$LOG" 2>&1

echo "Starting wolfSSL 5.7.6 build"
date
uname -a
sw_vers
gcc --version

MACHINE=`uname -m`

case "$MACHINE" in
    "Power Macintosh"|ppc|powerpc)
        echo "PowerPC confirmed: $MACHINE"
        ;;
    *)
        echo "Unexpected architecture: $MACHINE"
        exit 1
        ;;
esac

if [ ! -f "$ARCHIVE" ]; then
    echo "Archive not found:"
    echo "$ARCHIVE"
    exit 1
fi

echo "Testing archive"
tar -tzf "$ARCHIVE" >/dev/null

echo "Extracting archive"
tar -xzf "$ARCHIVE" -C "$SRC"

SOURCE_DIR=`find "$SRC" -type f -name configure -print | head -1 | sed 's,/configure$,,'`

if [ -z "$SOURCE_DIR" ]; then
    echo "configure script not found"
    exit 1
fi

echo "Source directory:"
echo "$SOURCE_DIR"

cd "$SOURCE_DIR"

echo "Configuring wolfSSL"

CFLAGS="-O2 -arch ppc -mmacosx-version-min=10.4 -fno-common -DWOLFSSL_NO_ASM"
export CFLAGS

CPPFLAGS="-DWOLFSSL_NO_ASM -DWOLFSSL_SP_4096"
export CPPFLAGS

CC=gcc
export CC

./configure \
    --prefix="$STAGE" \
    --enable-static \
    --disable-shared \
    --enable-tls13 \
    --disable-oldtls \
    --enable-sni \
    --enable-ecc \
    --enable-aesgcm \
    --disable-dtls \
    --disable-examples \
    --disable-crypttests \
    --disable-benchmark \
    --disable-sys-ca-certs \
    --enable-altcertchains \
    --enable-sp

# Explicitly enable RSA 4096 SP support on 32-bit PowerPC
if ! grep -q "^#define WOLFSSL_SP_4096" wolfssl/options.h; then
    echo "#undef  WOLFSSL_SP_4096" >> wolfssl/options.h
    echo "#define WOLFSSL_SP_4096" >> wolfssl/options.h
fi

echo "Building wolfSSL"
make

echo "Installing into private stage"
make install

echo "Build completed"

ls -l "$STAGE/lib"
file "$STAGE/lib/libwolfssl.a"

echo "SUCCESS"
