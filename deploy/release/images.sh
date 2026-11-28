#!/usr/bin/env bash
# Prints every image an install can run at a version, one per line: each layout and the monitoring
# profile. kit.sh saves these into an offline bundle; a test runs this on every check, since only a
# tag reaches kit.sh's bundle step.
#
#   deploy/release/images.sh <version> <compose-dir>
set -euo pipefail

version="${1:?version}"
compose="${2:?compose-dir}"
settings="$(mktemp)"
trap 'rm -f "$settings"' EXIT

# A stand-in for every variable the files demand (`${NAME}` or `${NAME:?…}`), read from the files
# themselves so a new required setting cannot break the release. Variables with a default keep it:
# the registry is one.
files=("$compose/nexovue.yaml" "$compose/nexovue.kafka3.yaml")
{
    echo "NEXOVUE_VERSION=$version"
    grep -ohE '\$\{[A-Za-z_][A-Za-z0-9_]*(\}|:?\?)' "${files[@]}" \
        | sed -E 's/^\$\{([A-Za-z0-9_]+).*/\1/' | sort -u | grep -vx NEXOVUE_VERSION | sed 's/$/=x/'
} > "$settings"

listed="$(docker compose --env-file "$settings" -f "${files[0]}" -f "${files[1]}" \
    --profile monitoring config --images)"
sort -u <<< "$listed"
