#!/bin/bash
# Makes the identity that build.sh signs Perch with: a certificate of its own, in a keychain of
# its own in ~/.perch-signing. Run it once. Running it again changes nothing.
#
# Why: macOS keeps Screen Recording, Accessibility and the other grants with the signature of
# the app they were given to. An ad-hoc signature is new on every build, so every build lost the
# grants, while System Settings still showed Perch switched on. With one identity the signature
# stays the same from build to build, and the grants stay too.
#
# The certificate is self-signed and only says "this is the Perch built on this Mac". It does
# not make Perch notarized. The keychain's password sits beside it so that build.sh can unlock
# it without asking; neither file belongs in the repository, which is why they are in the home folder.
set -euo pipefail

DIR="${PERCH_SIGN_DIR:-$HOME/.perch-signing}"
NAME="Perch Local Signing"
KEYCHAIN="$DIR/signing.keychain-db"

if [ -f "$KEYCHAIN" ] && [ -f "$DIR/password" ]; then
  security unlock-keychain -p "$(cat "$DIR/password")" "$KEYCHAIN"
  if security find-identity -p codesigning "$KEYCHAIN" | grep -q "\"$NAME\""; then
    echo "The signing identity is already in $KEYCHAIN."
    exit 0
  fi
fi
if [ -e "$KEYCHAIN" ]; then
  echo "$KEYCHAIN is there but has no usable identity. Move $DIR away, then run this again." >&2
  exit 1
fi

umask 077
mkdir -p "$DIR"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PASSWORD="$(/usr/bin/openssl rand -hex 24)"
printf '%s\n' "$PASSWORD" > "$DIR/password"

cat > "$WORK/request.cnf" <<EOF
[req]
distinguished_name = name
x509_extensions = uses
prompt = no
[name]
CN = $NAME
[uses]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF
# Twenty years: a new certificate would be a new signature, and the grants would go once more.
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config "$WORK/request.cnf" \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -name "$NAME" -passout "pass:$PASSWORD" -out "$WORK/identity.p12"

security create-keychain -p "$PASSWORD" "$KEYCHAIN"
# No timeout, so a long build does not find it locked again.
security set-keychain-settings "$KEYCHAIN"
security unlock-keychain -p "$PASSWORD" "$KEYCHAIN"
security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$PASSWORD" -T /usr/bin/codesign >/dev/null
# Lets codesign use the key without a window asking for the keychain's password.
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$PASSWORD" "$KEYCHAIN" >/dev/null

echo "Made the signing identity \"$NAME\" in $KEYCHAIN."
echo "build.sh uses it from now on. Allow Perch once more in System Settings after the next install; the grants then stay."
