#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="${ANSIGHT_HARNESS_VERSION:-}"
skip_cocoapods=false
skip_swiftpm_tag=false

usage() {
  cat <<'EOF'
Usage: scripts/validate-published-sdk-packages.sh [options]

Checks that the published SDK package versions are visible from public package
registries and that the SwiftPM release tag is consumable from the repository
root.

Options:
  --version VERSION       Version to validate. Defaults to src/react-native/package.json.
  --skip-cocoapods        Skip owned CocoaPods specs repository checks.
  --skip-swiftpm-tag      Skip the Git tag root Package.swift check.

Environment:
  ANSIGHT_HARNESS_VERSION Default version to validate.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version)
      version="${2:?missing version}"
      shift 2
      ;;
    --skip-cocoapods)
      skip_cocoapods=true
      shift
      ;;
    --skip-swiftpm-tag)
      skip_swiftpm_tag=true
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown argument '$1'" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ -z "${version}" ]]; then
  if ! command -v node >/dev/null 2>&1; then
    echo "error: node is required when --version is omitted" >&2
    exit 1
  fi
  version="$(node -p "require('${repo_root}/src/react-native/package.json').version")"
fi

failures=0

check() {
  local label="$1"
  shift

  printf '%-58s' "${label}"
  if "$@" >/tmp/ansight-validation-check.log 2>&1; then
    printf 'OK\n'
  else
    printf 'FAIL\n'
    sed 's/^/  /' /tmp/ansight-validation-check.log >&2
    failures=$((failures + 1))
  fi
}

check_url() {
  local url="$1"
  curl -fsSL --retry 2 --retry-delay 2 "${url}" >/dev/null
}

check_maven_artifact() {
  local artifact_id="$1"
  check \
    "Maven Central ${artifact_id}" \
    check_url "https://repo1.maven.org/maven2/ai/ansight/${artifact_id}/${version}/${artifact_id}-${version}.pom"
}

check_nuget_package() {
  local package_id="$1"
  local normalized_id
  normalized_id="$(printf '%s' "${package_id}" | tr '[:upper:]' '[:lower:]')"
  check \
    "NuGet ${package_id}" \
    check_url "https://api.nuget.org/v3-flatcontainer/${normalized_id}/${version}/${normalized_id}.${version}.nupkg"
}

check_npm_package() {
  local package_name="$1"
  local resolved_version
  resolved_version="$(npm view "${package_name}@${version}" version --silent)"
  [[ "${resolved_version}" == "${version}" ]]
}

check_podspec() {
  local pod_name="$1"
  local repository="${ANSIGHT_COCOAPODS_REPO:-ansight}"
  local specification="${CP_HOME_DIR:-${HOME}/.cocoapods}/repos/${repository}/Specs/${pod_name}/${version}/${pod_name}.podspec.json"
  if [[ ! -f "${specification}" ]]; then
    specification="${CP_HOME_DIR:-${HOME}/.cocoapods}/repos/${repository}/${pod_name}/${version}/${pod_name}.podspec.json"
  fi
  [[ -f "${specification}" ]] && pod ipc spec "${specification}" >/dev/null
}

check_swiftpm_root_manifest() {
  swift package --package-path "${repo_root}" describe >/dev/null
}

check_swiftpm_tag_manifest() {
  git -C "${repo_root}" show "v${version}:Package.swift" >/dev/null
}

echo "Validating published Ansight SDK packages at ${version}"
echo

for package_id in \
  Ansight.Native.Android.Binding \
  Ansight.Native.Apple.Binding \
  Ansight.Protocol \
  Ansight.Core \
  Ansight.Pencil.Native.Apple.Binding \
  Ansight.Pencil \
  Ansight.Annotations \
  Ansight.Motion \
  Ansight.Connectivity \
  Ansight.OfflineCapture \
  Ansight.Pairing \
  Ansight.Profiling.DotNet \
  Ansight.Tools.Database \
  Ansight.Tools.FileSystem \
  Ansight.Tools.Preferences \
  Ansight.Tools.Clipboard \
  Ansight.Tools.Reflection \
  Ansight.Tools.SecureStorage \
  Ansight.Tools.VisualTree \
  Ansight \
  Ansight.Tools.Maui \
  Ansight.Maui \
  Ansight.Tools.Avalonia \
  Ansight.Avalonia; do
  check_nuget_package "${package_id}"
done

for artifact in \
  ansight-core-android \
  ansight-pairing-android \
  ansight-annotations-android \
  ansight-motion-android \
  ansight-connectivity-android \
  ansight-tools-visualtree-android \
  ansight-tools-filedescriptordiagnostics-android \
  ansight-tools-jnireferencediagnostics-android \
  ansight-tools-filesystem-android \
  ansight-tools-preferences-android \
  ansight-tools-clipboard-android \
  ansight-tools-securestorage-android \
  ansight-tools-database-android \
  ansight-tools-reflection-android \
  ansight-purchases-googleplay-android \
  ansight-android; do
  check_maven_artifact "${artifact}"
done

check "npm @ansight/react-native" check_npm_package "@ansight/react-native"
check "npm @ansight/capacitor" check_npm_package "@ansight/capacitor"
check "npm @ansight/react-native-pencil" check_npm_package "@ansight/react-native-pencil"
check "npm @ansight/capacitor-pencil" check_npm_package "@ansight/capacitor-pencil"
check "npm @ansight/pencil-runtime" check_npm_package "@ansight/pencil-runtime"
check "pub.dev ansight_pencil" check_url "https://pub.dev/api/packages/ansight_pencil/versions/${version}"
check \
  "pub.dev ansight_flutter" \
  check_url "https://pub.dev/api/packages/ansight_flutter/versions/${version}"

if [[ "${skip_cocoapods}" != "true" ]]; then
  if command -v pod >/dev/null 2>&1; then
    for pod_name in \
      CAnsightWebP \
      AnsightCore \
      AnsightPencilRuntime \
      AnsightPencil \
      AnsightAnnotations \
      AnsightMotion \
      AnsightConnectivity \
      AnsightPairingQR \
      AnsightToolsPreferences \
      AnsightToolsClipboard \
      AnsightToolsFileDescriptorDiagnostics \
      AnsightToolsFileSystem \
      AnsightToolsDatabase \
      AnsightToolsReflection \
      AnsightToolsSecureStorage \
      AnsightToolsVisualTree \
      Ansight \
      AnsightObjC; do
      check "CocoaPods ${pod_name}" check_podspec "${pod_name}"
    done
  else
    echo "Skipping CocoaPods checks because pod is not installed."
  fi
fi

check "SwiftPM current checkout root Package.swift" check_swiftpm_root_manifest

if [[ "${skip_swiftpm_tag}" != "true" ]]; then
  check "SwiftPM tag v${version} root Package.swift" check_swiftpm_tag_manifest
fi

rm -f /tmp/ansight-validation-check.log

if (( failures > 0 )); then
  echo
  echo "${failures} published package validation check(s) failed." >&2
  exit 1
fi

echo
echo "All published package validation checks passed."
