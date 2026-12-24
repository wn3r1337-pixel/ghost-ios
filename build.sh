#!/bin/bash
# Собирает приложение на Mac из GitHub Actions: официальный Telegram-iOS + ghost.patch. Запускает .github/workflows/build.yml
set -euo pipefail
COMMIT=4334a025cfdfcbf10ed5d98d5f07914797e7c19f     # Telegram-iOS 13.5
HERE="$(cd "$(dirname "$0")" && pwd)"; SRC=/Users/Shared/telegram-ios
[ -n "${TG_API_ID:-}" ] || export TG_API_ID=1 TG_API_HASH=00000000000000000000000000000000      # пробная сборка без ключей, приложение никуда не выкладывается

sudo rm -rf /Users/runner/Library/Android /Users/runner/.dotnet /Users/runner/.ghcup 2>/dev/null || true      # место на диске
xcrun simctl delete all 2>/dev/null || true; df -h /

sudo mkdir -p /Users/Shared; sudo chown "$(whoami)" /Users/Shared; rm -rf "$SRC"
git init -q "$SRC"; cd "$SRC"
git remote add origin https://github.com/TelegramMessenger/Telegram-iOS.git
git fetch -q --depth 1 origin "$COMMIT"; git checkout -q FETCH_HEAD
git apply --check "$HERE/ghost.patch"; git apply "$HERE/ghost.patch"
git submodule update --init --recursive --depth 1 --jobs 8 || git submodule update --init --recursive --jobs 8

# Учебные профили подписи в исходниках Telegram просрочены (30.10.2026). Подписывать приложение будет твой Apple ID, поэтому срок не проверяем.
python3 - <<'EOF'
p = "build-system/bazel-rules/rules_apple/tools/plisttool/plisttool.py"
s = open(p).read(); a = "if expire and expire < datetime.datetime.now():"
if a not in s: raise SystemExit("не нашёл проверку срока профиля: " + p)
open(p, "w").write(s.replace(a, "if False:"))
EOF

XCODE=$(python3 -c 'import json;print(json.load(open("versions.json"))["xcode"])')
sudo xcode-select -s "/Applications/Xcode_$XCODE.app/Contents/Developer"; xcodebuild -version

python3 - <<'EOF'
import json, os
c = json.load(open("build-system/appstore-configuration.json"))
c.update(api_id=os.environ["TG_API_ID"].strip(), api_hash="ghostghostghostghostghostghostgh", enable_icloud=False, enable_siri=False)
json.dump(c, open("build-system/ghost-configuration.json", "w"))
EOF

python3 build-system/Make/ImportCertificates.py --path build-system/fake-codesigning/certs
mkdir -p /Users/Shared/bazel-cache /Users/Shared/out
set +e
env -u TG_API_HASH python3 -u build-system/Make/Make.py --bazelUserRoot=/private/var/tmp/_bazel_containerhost --cacheDir=/Users/Shared/bazel-cache build \
  --configurationPath=build-system/ghost-configuration.json --codesigningInformationPath=build-system/fake-codesigning \
  --configuration=release_arm64 --buildNumber="$((40000 + ${GITHUB_RUN_NUMBER:-1}))" --outputBuildArtifactsPath=/Users/Shared/out 2>&1 | tee /Users/Shared/build.log
CODE=${PIPESTATUS[0]}; set -e
if [ "$CODE" != 0 ]; then      # ошибки компилятора — в сводку запуска
  grep -E "(error|fatal error):" /Users/Shared/build.log | sort -u | head -9 | cut -c1-600 | sed "s/^/::error::/"
  exit "$CODE"
fi
cd /Users/Shared; rm -rf ready; mkdir ready
python3 "$HERE/finish.py" out/Telegram.ipa ready/ghost.ipa
Z=$(command -v 7zz || command -v 7z || true)
if [ -z "$Z" ]; then brew install -q sevenzip; Z=$(command -v 7zz); fi
"$Z" a -bso0 -mx=0 -mhe=on -p"$TG_API_HASH" ready/ghost.7z ready/ghost.ipa; rm ready/ghost.ipa      # файлы открытого репозитория видят все, поэтому под паролем
ls -la ready
