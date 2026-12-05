#!/bin/sh
# DocC 문서를 GitHub Pages에 올릴 정적 사이트로 만들어요.
#
#   sh Scripts/build-docs.sh [출력 폴더] [hosting base path]
#
# - <출력>/              → Pulse 문서 (https://<user>.github.io/<base>/documentation/pulse/)
# - <출력>/core/         → PulseCore 문서 (…/<base>/core/documentation/pulsecore/)
# - <출력>/index.html    → Pulse 문서로 이동
#
# docc merge로 두 모듈을 한 아카이브로 합치면 PulseCore 페이지가 그려지지 않아서 따로 올려요.
set -eu

OUT=${1:-.build/docs-site}
BASE=${2:-Pulse}
DERIVED=.build/docc

rm -rf "$OUT"
xcodebuild docbuild \
    -scheme Pulse \
    -destination 'generic/platform=macOS' \
    -derivedDataPath "$DERIVED" \
    -quiet

ARCHIVES="$DERIVED/Build/Products/Debug"
xcrun docc process-archive transform-for-static-hosting "$ARCHIVES/Pulse.doccarchive" \
    --hosting-base-path "$BASE" --output-path "$OUT"
xcrun docc process-archive transform-for-static-hosting "$ARCHIVES/PulseCore.doccarchive" \
    --hosting-base-path "$BASE/core" --output-path "$OUT/core"

cat > "$OUT/index.html" <<HTML
<!DOCTYPE html>
<meta charset="utf-8">
<title>Pulse Documentation</title>
<meta http-equiv="refresh" content="0; url=documentation/pulse/">
<link rel="canonical" href="documentation/pulse/">
<a href="documentation/pulse/">Pulse 문서로 이동</a>
HTML

echo "문서 사이트: $OUT"
