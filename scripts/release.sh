#!/bin/sh
# Builds artifact-bundle-gen for arm64 and x86_64 and packages it as an artifact bundle
# with its own plugin: ArtifactBundleGen ships itself.
#
#   scripts/release.sh 0.1.0
#
# Writes artifact-bundle-gen.artifactbundle.zip in the package folder and prints its checksum.
set -eu

version="${1:?usage: scripts/release.sh <version>}"
cd "$(dirname "$0")/.."

current=$(sed -n 's/.*static let current = "\(.*\)"/\1/p' Sources/artifact-bundle-gen/ArtifactBundleGenVersion.swift)
if [ "$current" != "$version" ]; then
    echo "ArtifactBundleGenVersion.current is $current, not $version. Update it first." >&2
    exit 1
fi

swift build -c release --arch arm64 --arch x86_64 --product artifact-bundle-gen

swift package --allow-writing-to-package-directory generate-artifact-bundle \
    --executable-name artifact-bundle-gen \
    --build-config release \
    --package-version "$version" \
    --include-resource-path LICENSE

echo "checksum: $(swift package compute-checksum artifact-bundle-gen.artifactbundle.zip)"
