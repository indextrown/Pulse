#!/bin/sh
# README의 이징 · 재생 GIF를 프레임 단위로 렌더링해 docs/assets에 저장해요.
#
#   sh Scripts/render-readme-gifs.sh
#
# Tests/PulseTests/ReadmeGIFRenderer.swift가 1/50초마다 PNG를 그리고, ffmpeg가 GIF로 묶어요.
# 시뮬레이터 녹화와 달리 프레임을 잃지 않아 끊김 없이 반복돼요. ffmpeg가 필요해요.
set -eu

FRAMES=${TMPDIR:-/tmp}/pulse-readme-frames
rm -rf "$FRAMES"
mkdir -p "$FRAMES"

PULSE_README_FRAMES="$FRAMES" swift test --filter ReadmeGIFRenderer

for dir in "$FRAMES"/*/; do
    name=$(basename "$dir")
    ffmpeg -v error -y -framerate 50 -i "$dir/f%04d.png" \
        -vf "split[a][b];[a]palettegen=stats_mode=diff:max_colors=96[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
        -loop 0 "docs/assets/$name.gif"
    echo "docs/assets/$name.gif"
done
