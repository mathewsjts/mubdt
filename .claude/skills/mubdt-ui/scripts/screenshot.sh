#!/bin/bash
# Opens build/MUBDT.app on one screen and saves a screenshot of its window.
# usage: screenshot.sh <cavebot|healer|calibration|log> <out.png> [light]
set -euo pipefail
module=$1
out=$2
cd "$(dirname "$0")/../../../.."

args=(-module "$module")
# Forces the light appearance; without it the app follows the system.
[[ ${3:-} == light ]] && args+=(-NSRequiresAquaSystemAppearance YES)

pkill -x MUBDT || true
sleep 1
open -n build/MUBDT.app --args "${args[@]}"
sleep 4
id=$(swift "$(dirname "$0")/window-id.swift" | head -1)
[[ -n $id ]] || { echo "MUBDT window not found" >&2; exit 1; }
screencapture -l"$id" -o "$out"
sips -Z 1600 "$out" >/dev/null
echo "$out"
