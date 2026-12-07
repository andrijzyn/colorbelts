#!/bin/sh
# Builds dist/ColorfulBelts2_<version>.zip for the mod portal: the mod files inside a
# ColorfulBelts2_<version>/ folder, as Factorio expects. Repo-only files (README, this script,
# git files) are left out.
set -eu
cd "$(dirname "$0")"
name=$(python3 -c 'import json; print(json.load(open("info.json"))["name"])')
version=$(python3 -c 'import json; print(json.load(open("info.json"))["version"])')
dir="${name}_${version}"
rm -rf "dist/$dir" "dist/$dir.zip"
mkdir -p "dist/$dir"
cp -r info.json changelog.txt LICENSE thumbnail.png settings.lua data-final-fixes.lua control.lua \
      locale graphics "dist/$dir/"
(cd dist && python3 -c 'import shutil, sys; shutil.make_archive(sys.argv[1], "zip", ".", sys.argv[1])' "$dir")
rm -rf "dist/$dir"
echo "dist/$dir.zip"
