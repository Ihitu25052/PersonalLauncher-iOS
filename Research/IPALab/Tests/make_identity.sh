#!/usr/bin/env bash
# Throwaway CA, certificate, .p12 and profile for tests. Nothing here is an Apple credential.
set -euo pipefail
out="$1"; openssl="${OPENSSL:-openssl}"; mkdir -p "$out"; cd "$out"
"$openssl" req -x509 -newkey rsa:2048 -nodes -days 30 -keyout ca.key -out ca.pem -subj "/CN=PL Test CA" 2>/dev/null
"$openssl" req -newkey rsa:2048 -nodes -keyout leaf.key -out leaf.csr -subj "/CN=Apple Development: test/OU=TESTTEAM01/O=Test" 2>/dev/null
printf 'keyUsage=digitalSignature\nextendedKeyUsage=codeSigning\n' > ext
"$openssl" x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial -days 30 -extfile ext -out leaf.pem 2>/dev/null
"$openssl" pkcs12 -export -inkey leaf.key -in leaf.pem -certfile ca.pem -passout pass:secret -out test.p12
"$openssl" pkcs12 -export -inkey leaf.key -in leaf.pem -certfile ca.pem -passout pass: -out nopass.p12
"$openssl" pkcs12 -export -inkey leaf.key -in leaf.pem -certfile ca.pem -certpbe PBE-SHA1-3DES -keypbe PBE-SHA1-3DES -macalg sha1 -passout pass: -out nopass3des.p12
der=$("$openssl" x509 -in leaf.pem -outform DER | base64 | tr -d '\n')
cat > profile.plist <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>TeamIdentifier</key><array><string>TESTTEAM01</string></array>
<key>DeveloperCertificates</key><array><data>$der</data></array>
<key>Entitlements</key><dict><key>application-identifier</key><string>TESTTEAM01.com.personal.launcher.ipalab</string><key>get-task-allow</key><true/></dict>
</dict></plist>
P
"$openssl" cms -sign -in profile.plist -signer leaf.pem -inkey leaf.key -outform DER -nodetach -binary -out test.mobileprovision
