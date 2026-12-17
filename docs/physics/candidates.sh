#!/usr/bin/env bash
# Descarga aislada para revisión. Sin submódulos, instalación ni ejecución de los recursos.
set -euo pipefail
root=$(mktemp -d)
echo "$root"
while read -r repo revision; do
    dir="$root/${repo##*/}"
    git init -q "$dir"
    git -C "$dir" fetch -q --depth=1 "https://github.com/$repo.git" "$revision"
    git -C "$dir" checkout -q --detach FETCH_HEAD
    test "$(git -C "$dir" rev-parse HEAD)" = "$revision"
    test -s "$dir/LICENSE"
    echo "$repo $(git -C "$dir" log -1 --format=%cs)"
    git -C "$dir" ls-files '*.luau' '*.lua' '*.rbxm' '*.rbxmx' > "$dir.inventory"
    git -C "$dir" grep -nE 'require\(|HttpService|loadstring|InsertService|RemoteEvent|RemoteFunction' -- '*.luau' '*.lua' > "$dir.review" || test "$?" = 1
done <<'PINS'
OpenDriveLabs/OpenChassis 4caa7228c9bf1a0bddfd3b4a06a3e769ab02cf62
Ransomwave/Raycer ce1d4ab3f0e171da7cee6b2e288d6d93df5ed661
lisphm/A-Chassis 4b54eaa2f4f8cf9dcf6e76caad197ad32fdb3d0a
infantry2kki/Improved-Raycast-Suspension-System 5bf7f9f32e014e7f44e28269bb12e38dc8a1d4af
PINS
