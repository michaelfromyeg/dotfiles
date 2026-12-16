#!/usr/bin/env bash

# Tests for scripts/android.sh, run against a fake adb that keeps one device's
# installed packages in a file and logs the commands that change it.
# Usage: bash tests/android.sh

root="$(cd "$(dirname "$0")/.." && pwd)"
failures=0

# new_device CHARACTERISTICS PACKAGE...: a fresh device and empty manifests.
new_device() {
  work=$(mktemp -d)
  mkdir "$work/repo" "$work/private"
  echo "$1" >"$work/characteristics"
  shift
  printf '%s\n' "$@" >"$work/packages"
  : >"$work/changes"
  cat >"$work/adb" <<'ADB'
#!/usr/bin/env bash
state=$(dirname "$0")
[[ $1 == devices ]] && printf 'List of devices attached\nSERIAL\tdevice\n' && exit
shift 3 # -s SERIAL shell
case "$*" in
  "getprop ro.build.characteristics") cat "$state/characteristics" ;;
  "getprop "*) echo "Fake" ;;
  "pm list packages"*) sed 's/^/package:/' "$state/packages" ;;
  "settings get "*) echo "null" ;;
  "pm uninstall "*)
    echo "$*" >>"$state/changes"
    grep -vxF "${!#}" "$state/packages" >"$state/left"
    mv "$state/left" "$state/packages"
    ;;
  *) echo "$*" >>"$state/changes" ;;
esac
ADB
  chmod +x "$work/adb"
  # A tiny stand-in for UAD-ng's list, so no test downloads the real one.
  cat >"$work/uad.json" <<'UAD'
{
  "com.bloat": { "list": "Oem", "description": "Promo app\nmore detail", "removal": "Recommended" },
  "com.kept": { "list": "Oem", "description": "Wanted app", "removal": "Recommended" },
  "com.core": { "list": "Aosp", "description": "System core", "removal": "Unsafe" }
}
UAD
}

# Run the script as `dotfiles android` would; $dry defaults to a real run.
android() {
  ADB="$work/adb" DOTFILES_PRIVATE="$work/private" script_dir="$work/repo" UAD_LISTS="$work/uad.json" \
    dry="${1:-0}" bash "$root/scripts/android.sh" </dev/null
}

expect() {
  if [[ $2 != "$3" ]]; then
    echo "FAIL: $1: expected '$3', got '$2'"
    failures=$((failures + 1))
  fi
}

new_device nosdcard com.junk com.kept
echo "remove com.junk  # bloatware" >"$work/repo/Androidfile"
android >/dev/null
expect "removes only listed apps" "$(cat "$work/packages")" "com.kept"

new_device nosdcard com.junk
echo "remove com.junk" >"$work/repo/Androidfile"
android 2 >/dev/null
expect "dry run changes nothing" "$(cat "$work/packages")" "com.junk"

new_device tablet com.a com.b
printf '[phone]\nremove com.a\n[tablet]\nremove com.b\n' >"$work/repo/Androidfile"
android >/dev/null
expect "a tablet ignores [phone]" "$(cat "$work/packages")" "com.a"

new_device nosdcard com.a com.b
printf '[phone]\nremove com.a\n[tablet]\nremove com.b\n' >"$work/repo/Androidfile"
android >/dev/null
expect "a phone ignores [tablet]" "$(cat "$work/packages")" "com.b"

new_device nosdcard com.a com.b
printf '[tablet]\nremove com.a\n' >"$work/repo/Androidfile"
echo "remove com.b" >"$work/private/Androidfile"
android >/dev/null
expect "a section ends with its file" "$(cat "$work/packages")" "com.a"

new_device nosdcard com.old
echo "replace com.old com.new" >"$work/repo/Androidfile"
output=$(android)
expect "keeps an app until its replacement is installed" "$(cat "$work/packages")" "com.old"
expect "reports the missing replacement" "$(grep -c 'Missing: .*id=com.new$' <<<"$output")" "1"

new_device nosdcard com.old com.new
echo "replace com.old com.new" >"$work/repo/Androidfile"
android >/dev/null
expect "removes a replaced app" "$(cat "$work/packages")" "com.new"

new_device nosdcard com.kept
printf 'setting global speed 0.5\nshell cmd uimode night yes\n' >"$work/repo/Androidfile"
android >/dev/null
expect "applies settings and commands" "$(cat "$work/changes")" \
  "$(printf 'settings put global speed 0.5\ncmd uimode night yes')"

new_device nosdcard com.kept
echo "setting secure autofill_service com.vault/com.vault.Autofill" >"$work/repo/Androidfile"
android >/dev/null
expect "a setting waits for the app it names" "$(cat "$work/changes")" ""

new_device nosdcard com.vault
echo "setting secure autofill_service com.vault/com.vault.Autofill" >"$work/repo/Androidfile"
android >/dev/null
expect "a setting applies once its app is there" "$(cat "$work/changes")" \
  "settings put secure autofill_service com.vault/com.vault.Autofill"

new_device nosdcard com.core com.junk
printf 'remove com.core\nremove com.junk\n' >"$work/repo/Androidfile"
android >/dev/null
expect "never removes what UAD-ng rates Unsafe" "$(cat "$work/packages")" "com.core"

new_device nosdcard com.bloat com.kept com.other
echo "keep com.kept" >"$work/repo/Androidfile"
output=$(android)
expect "suggests UAD-ng's Recommended removals" "$(grep -c '^  com\.bloat  *Promo app$' <<<"$output")" "1"
expect "keep silences a suggestion" "$(grep -c '^  com\.kept  ' <<<"$output")" "0"
expect "suggests nothing UAD-ng doesn't rate Recommended" "$(grep -c '^  com\.other  ' <<<"$output")" "0"

new_device nosdcard com.bloat
echo "remove com.bloat" >"$work/repo/Androidfile"
android 2 | grep -q 'UAD-ng recommends'
expect "doesn't suggest what an Androidfile already removes" "$?" "1"

if ((failures)); then
  exit 1
fi
echo "All android tests passed"
