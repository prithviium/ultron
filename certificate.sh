#!/bin/bash
# Makes a certificate only for signing Jarvis on this Mac, in a keychain of its own (the login keychain is not touched, and nothing is
# set to trust it). With it every build counts as the same app, so macOS keeps the permissions you gave. To undo: delete the folder.
set -e
D="$HOME/Library/Application Support/Jarvis/signing" K="$HOME/Library/Application Support/Jarvis/signing/jarvis.keychain-db"
[ -f "$K" ] && { echo "Already there."; exit 0; }
umask 077; mkdir -p "$D"; T=$(mktemp -d); trap 'rm -rf "$T"; [ -n "$DONE" ] || rm -rf "${D:?}"' EXIT # never leave a half-made one
/usr/bin/openssl rand -hex 24 > "$D/password"; P=$(cat "$D/password")
printf '[req]\ndistinguished_name=n\nx509_extensions=e\nprompt=no\n[n]\nCN=Jarvis Local Signing\n[e]\nbasicConstraints=critical,CA:false\nkeyUsage=critical,digitalSignature\nextendedKeyUsage=critical,codeSigning\n' > "$T/c"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 -config "$T/c" -keyout "$T/key" -out "$T/crt" 2>/dev/null
/usr/bin/openssl pkcs12 -export -inkey "$T/key" -in "$T/crt" -out "$T/jarvis.p12" -passout "pass:$P"
security create-keychain -p "$P" "$K"; security set-keychain-settings "$K"; security unlock-keychain -p "$P" "$K"
security import "$T/jarvis.p12" -f pkcs12 -k "$K" -P "$P" -T /usr/bin/codesign >/dev/null
security set-key-partition-list -S apple-tool:,apple: -s -k "$P" "$K" >/dev/null
security find-identity -p codesigning "$K" | grep -q "Jarvis Local Signing"
DONE=1; echo "Certificate made."
