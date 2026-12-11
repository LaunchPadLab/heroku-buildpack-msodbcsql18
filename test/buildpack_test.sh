#!/usr/bin/env bash

set -euo pipefail

REPOSITORY_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# shellcheck source=../lib/package.sh
source "${REPOSITORY_ROOT}/lib/package.sh"

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_contains() {
  local file="$1"
  local expected="$2"

  grep -Fq "${expected}" "${file}" ||
    fail "Expected ${file} to contain: ${expected}"
}

workspace="$(mktemp -d)"
trap 'rm -rf "${workspace}"' EXIT

build_dir="${workspace}/build"
cache_dir="${workspace}/cache"
env_dir="${workspace}/env"
mkdir -p "${build_dir}" "${cache_dir}" "${env_dir}"

detect_output="$("${REPOSITORY_ROOT}/bin/detect" "${build_dir}")"
[[ "${detect_output}" == "LaunchPadLab Microsoft ODBC Driver 18" ]] ||
  fail "Unexpected detect output: ${detect_output}"

failure_output="${workspace}/failure.log"
if STACK=heroku-24 "${REPOSITORY_ROOT}/bin/compile" \
  "${build_dir}" "${cache_dir}" "${env_dir}" > "${failure_output}" 2>&1; then
  fail "Compile accepted an unsupported stack."
fi
assert_contains "${failure_output}" "supports only the heroku-26 stack"

if STACK=heroku-26 "${REPOSITORY_ROOT}/bin/compile" \
  "${build_dir}" "${cache_dir}" "${env_dir}" > "${failure_output}" 2>&1; then
  fail "Compile accepted missing EULA consent."
fi
assert_contains "${failure_output}" "Set ACCEPT_EULA=Y"

printf 'Y\n' > "${env_dir}/ACCEPT_EULA"
STACK=heroku-26 "${REPOSITORY_ROOT}/bin/compile" \
  "${build_dir}" "${cache_dir}" "${env_dir}"

driver_path="${build_dir}/.microsoft/opt/microsoft/msodbcsql18/lib64/${MSODBCSQL_DRIVER_LIBRARY}"
license_path="${build_dir}/.microsoft/usr/share/doc/msodbcsql18/LICENSE.txt"
acceptance_path="${build_dir}/.microsoft/opt/microsoft/msodbcsql18/ACCEPT_EULA"
profile_path="${build_dir}/.profile.d/launchpad-msodbcsql18.sh"
package_path="${cache_dir}/${MSODBCSQL_PACKAGE}"

[[ -f "${driver_path}" ]] || fail "Driver library was not extracted."
[[ -f "${license_path}" ]] || fail "Microsoft license was not preserved."
[[ -f "${acceptance_path}" ]] || fail "EULA acceptance marker was not created."
[[ -f "${profile_path}" ]] || fail "Runtime profile was not created."
echo "${MSODBCSQL_PACKAGE_SHA256}  ${package_path}" | sha256sum --check --status ||
  fail "Cached package does not match the pinned checksum."

HOME="${build_dir}" bash -c '
  set -euo pipefail
  source "$1"
  odbcinst -q -d -n "ODBC Driver 18 for SQL Server"
' _ "${profile_path}"

odbcinst_path="${build_dir}/.microsoft/odbc/odbcinst.ini"
assert_contains "${odbcinst_path}" "Driver=${driver_path}"

sentinel_path="${workspace}/sentinel"
printf 'must remain unchanged\n' > "${sentinel_path}"
rm -f "${package_path}"
ln -s "${sentinel_path}" "${package_path}"
rm -rf "${build_dir}"
STACK=heroku-26 "${REPOSITORY_ROOT}/bin/compile" \
  "${build_dir}" "${cache_dir}" "${env_dir}"
[[ "$(cat "${sentinel_path}")" == "must remain unchanged" ]] ||
  fail "Compile followed a symlinked package cache entry."
[[ ! -L "${package_path}" ]] ||
  fail "Compile retained a symlinked package cache entry."

printf 'tampered\n' > "${package_path}"
rm -rf "${build_dir}"
STACK=heroku-26 "${REPOSITORY_ROOT}/bin/compile" \
  "${build_dir}" "${cache_dir}" "${env_dir}"
echo "${MSODBCSQL_PACKAGE_SHA256}  ${package_path}" | sha256sum --check --status ||
  fail "Compile did not replace a tampered cache entry."

if git -C "${REPOSITORY_ROOT}" ls-files |
  grep -Eiq '\.(deb|so([.][0-9]+)*|rll)$'; then
  fail "Microsoft binaries must not be committed to this repository."
fi

echo "Buildpack tests passed."
