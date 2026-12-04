#!/bin/sh
# PulseCore가 UI 프레임워크에 의존하지 않는지, Sources/에 지운 우회 코드가 다시 들어오지 않았는지 확인합니다.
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

# 원점 규칙 B가 대신하는 최초 진입 우회 코드와 두 런타임 분기입니다(tech-spec R9).
workarounds='transitionCoordinator|keyWindow|CADisplayLink|RunLoop\.main\.perform|DispatchQueue\.main\.asyncAfter|Task\.sleep|PlaybackRuntimeSelector|UIDesignRequiresCompatibility|^[[:space:]]*import[[:space:]]+UIKit([[:space:]]|$)'

if matches=$(grep -rnE "$workarounds" Sources); then
    echo "Sources must not contain removed workaround code:" >&2
    echo "$matches" >&2
    exit 1
fi

echo "Sources workaround check OK"
