#!/bin/sh
# PulseCore가 UI 프레임워크에 의존하지 않는지 확인합니다.
# Core v3 원칙: "Pulse Core는 SwiftUI와 UIKit에 직접 의존하지 않습니다."
set -eu

cd "$(dirname "$0")/.."

forbidden='^[[:space:]]*(@_exported[[:space:]]+)?import[[:space:]]+(SwiftUI|UIKit|AppKit|QuartzCore|Combine|Observation)([[:space:]]|$)'

if matches=$(grep -rnE "$forbidden" Sources/PulseCore); then
    echo "PulseCore must not import UI frameworks:" >&2
    echo "$matches" >&2
    exit 1
fi

echo "PulseCore imports OK"
