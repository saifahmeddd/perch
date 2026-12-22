#!/bin/sh
# Makes the certificate that gives Perch one lasting identity. Run this once, then keep perch.p12 somewhere safe.
# Without it, macOS treats every update as a new app and asks again for things people already allowed.
# It costs nothing and does not involve Apple, so people still see the "unverified developer" note once.
set -eu
out="${1:?Say where to put it, outside this folder. For example: scripts/make-certificate.sh ~/perch-certificate}"
mkdir -p "$out" && chmod 700 "$out" && cd "$out"
[ ! -e perch.p12 ] || { echo "$out/perch.p12 already exists. A new one would give Perch a new identity." >&2; exit 1; }

umask 077
cat > settings <<'CNF'
[req]
prompt = no
distinguished_name = name
x509_extensions = use
[name]
CN = Perch
[use]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
CNF
password="$(/usr/bin/openssl rand -hex 16)"
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -config settings -keyout key.pem -out cert.pem 2>/dev/null
/usr/bin/openssl pkcs12 -export -name Perch -inkey key.pem -in cert.pem -out perch.p12 -passout "pass:$password"
printf '%s' "$password" > password.txt
rm -f settings key.pem cert.pem

cat <<DONE
Made $out/perch.p12 and $out/password.txt. Never put them in the repository.

To let GitHub sign releases, run these two in the Perch folder:
  base64 -i "$out/perch.p12" | gh secret set PERCH_CERTIFICATE
  gh secret set PERCH_CERTIFICATE_PASSWORD < "$out/password.txt"
DONE
