#!/bin/sh
set -eu
probe="${1:?usage: tools/balance/run.sh circuit|drift|slide|checkpoint|traffic|wall|feel|soak|career}"
here="$(cd "$(dirname "$0")" && pwd)"
sources="$here/../../iOS/Sources"
[ -f "$here/$probe.swift" ] || { echo "No probe named $probe" >&2; exit 1; }
build="$(mktemp -d)"
trap 'rm -rf "$build"' EXIT
cp "$here/$probe.swift" "$build/main.swift"
sdk="$(xcrun --sdk macosx --show-sdk-path)"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-ios17.0-macabi" -sdk "$sdk" \
    -Fsystem "$sdk/System/iOSSupport/System/Library/Frameworks" \
    "$sources/RaceRules.swift" "$sources/RaceHandling.swift" "$sources/RaceRivals.swift" "$sources/RaceLine.swift" "$sources/RaceSkillTracker.swift" \
    "$sources/RaceSession.swift" "$sources/RaceTrack.swift" "$sources/RaceTrackCatalog.swift" "$sources/RaceCareer.swift" "$sources/RaceCareerGoals.swift" \
    "$sources/GamePersistence.swift" "$sources/L10n.swift" "$sources/RacePaint.swift" \
    "$here/bots.swift" "$build/main.swift" -o "$build/probe"
shift
"$build/probe" "$@"
