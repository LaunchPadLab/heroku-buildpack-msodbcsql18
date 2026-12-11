#!/usr/bin/env bash

set -euo pipefail

REPOSITORY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=../lib/package.sh
source "${REPOSITORY_ROOT}/lib/package.sh"

MICROSOFT_KEY_URL="https://packages.microsoft.com/keys/microsoft-2025.asc"
MICROSOFT_KEY_FINGERPRINT="AA86F75E427A19DD33346403EE4D7792F748182B"
REPOSITORY_URL="https://packages.microsoft.com/ubuntu/26.04/prod"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

workspace="$(mktemp -d)"
trap 'rm -rf "${workspace}"' EXIT

key="${workspace}/microsoft.asc"
keyring="${workspace}/microsoft.gpg"
inrelease="${workspace}/InRelease"
packages_gz="${workspace}/Packages.gz"
packages="${workspace}/Packages"

curl --fail --location --proto '=https' --show-error --silent --tlsv1.2 \
  --output "${key}" "${MICROSOFT_KEY_URL}"

fingerprint="$(
  gpg --batch --show-keys --with-colons "${key}" 2>/dev/null |
    awk -F: '$1 == "fpr" { print $10; exit }'
)"
[[ "${fingerprint}" == "${MICROSOFT_KEY_FINGERPRINT}" ]] ||
  fail "Unexpected Microsoft signing key fingerprint: ${fingerprint}"

gpg --batch --yes --dearmor --output "${keyring}" "${key}"

curl --fail --location --proto '=https' --show-error --silent --tlsv1.2 \
  --output "${inrelease}" "${REPOSITORY_URL}/dists/resolute/InRelease"
curl --fail --location --proto '=https' --show-error --silent --tlsv1.2 \
  --output "${packages_gz}" \
  "${REPOSITORY_URL}/dists/resolute/main/binary-amd64/Packages.gz"

set +e
signature_output="$(
  gpgv --status-fd=1 --keyring "${keyring}" "${inrelease}" 2>&1
)"
set -e
printf '%s\n' "${signature_output}" |
  grep -Fq "[GNUPG:] VALIDSIG ${MICROSOFT_KEY_FINGERPRINT} " ||
  fail "Microsoft repository metadata signature verification failed."

packages_sha256="$(
  awk '
    $3 == "main/binary-amd64/Packages.gz" && length($1) == 64 {
      print $1
      exit
    }
  ' "${inrelease}"
)"
[[ -n "${packages_sha256}" ]] ||
  fail "Signed repository metadata did not list Packages.gz."
echo "${packages_sha256}  ${packages_gz}" | sha256sum --check --status ||
  fail "Packages.gz did not match Microsoft's signed repository metadata."

gzip --decompress --stdout "${packages_gz}" > "${packages}"

package_metadata="$(
  awk -v required_version="${MSODBCSQL_PACKAGE_VERSION}" '
    BEGIN { RS = ""; FS = "\n" }
    {
      package = ""
      version = ""
      checksum = ""
      filename = ""

      for (line_number = 1; line_number <= NF; line_number++) {
        if ($line_number ~ /^Package: /) package = substr($line_number, 10)
        if ($line_number ~ /^Version: /) version = substr($line_number, 10)
        if ($line_number ~ /^SHA256: /) checksum = substr($line_number, 9)
        if ($line_number ~ /^Filename: /) filename = substr($line_number, 11)
      }

      if (package == "msodbcsql18" && version == required_version) {
        print checksum "|" filename
        exit
      }
    }
  ' "${packages}"
)"

expected_metadata="${MSODBCSQL_PACKAGE_SHA256}|${MSODBCSQL_PACKAGE_PATH}"
[[ "${package_metadata}" == "${expected_metadata}" ]] ||
  fail "Pinned package does not match Microsoft's signed repository metadata."

echo "Microsoft package metadata verification passed."
