#!/usr/bin/env bash
# Put a run's pictures where a reviewer can open them: docs/seen/<version>/<name>/, small
# JPEGs committed to the branch the run is for. Synthetic people only. GitHub Actions only.
#   tools/local_stack/pictures.sh <folder of PNGs> <name>
set -euo pipefail
cd "$(dirname "$0")/../.."
[ "${GITHUB_ACTIONS:-}" = true ] || { echo "GitHub Actions only"; exit 1; }
case "$GITHUB_REF_NAME" in claude/*) ;; *) echo "only a claude/ branch keeps its pictures"; exit 0 ;; esac
FROM=$1 NAME=$2
V=$(sed -n 's/^MARKETING_VERSION = //p' AppVersion.xcconfig)
OUT="docs/seen/$V/$NAME"
command -v convert >/dev/null || { sudo apt-get update -qq; sudo apt-get install -y -qq imagemagick >/dev/null; }
rm -rf "$OUT"; mkdir -p "$OUT"
n=0 PATHS=("$OUT")
while IFS= read -r f; do
  rel=${f#"$FROM"/}; to="$OUT/$(echo "${rel%.png}" | sed 's#/shots/#-#; s#[/ ]#-#g').jpg"
  convert "$f" -resize '900x1400>' -strip -quality 80 "$to"; n=$((n + 1))
done < <(find "$FROM" -name '*.png' ! -path '*/profile/*' ! -name '????????-????-*' | sort)
echo "$n pictures"; [ "$n" -gt 0 ] || exit 1
# The store's set (docs/store/LISTING.md, in its order): the same frames, full size, no alpha.
case "$NAME" in iPhone) STORE=iphone-6.9 ;; iPad) STORE=ipad-13 ;; *) STORE= ;; esac
if [ -n "$STORE" ] && find "$FROM" \( -path "*/all/shots/*" -o -path "*/again/shots/*" \) -name screen-purchase.png | grep -q .; then
  i=0; rm -rf "branding/store-screenshots/$STORE"; mkdir -p "branding/store-screenshots/$STORE"
  for s in screen-unexamined screen-purchase screen-story screen-narrative screen-share import-check claude-wallet-on; do
    i=$((i + 1)); f=$(find "$FROM" \( -path "*/all/shots/*" -o -path "*/again/shots/*" \) -name "$s.png" | sort | head -1)
    [ -n "$f" ] || { echo "no $s for the store"; continue; }
    convert "$f" -background white -alpha remove -alpha off -strip "branding/store-screenshots/$STORE/0$i-${s#screen-}.png"
  done
  identify "branding/store-screenshots/$STORE"/*.png; PATHS+=("branding/store-screenshots/$STORE")
fi
git config user.name 'github-actions[bot]'; git config user.email '41898282+github-actions[bot]@users.noreply.github.com'
# On the branch's newest commit, whole folder for whole folder: another run may have saved its own
# pictures since this one began, and a rebase over those stops on a conflict.
KEEP=$(mktemp -d)
tar -cf "$KEEP/pictures.tar" "${PATHS[@]}"
for _ in 1 2 3 4; do
  git fetch -q origin "$GITHUB_REF_NAME"; git checkout -q -f --detach FETCH_HEAD
  rm -rf "${PATHS[@]}"; tar -xf "$KEEP/pictures.tar"; git add -A "${PATHS[@]}"
  git diff --cached --quiet && { echo "the same as before"; exit 0; }
  git commit -q -m "Pictures of $V: $NAME, with made-up data"
  git push -q origin "HEAD:$GITHUB_REF_NAME" && exit 0; sleep 5
done
exit 1
