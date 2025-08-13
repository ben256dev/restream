#!/usr/bin/env bash
set -euo pipefail

# load .env from this repo
ENV_FILE="$(cd "$(dirname "$0")" && pwd)/.env"
set -a; . "$ENV_FILE"; set +a

LOCAL_IN="rtmp://127.0.0.1:1937/youtube"
OUT="rtmp://a.rtmp.youtube.com/live2/${YOUTUBE_KEY}"

echo "Listening on:   $LOCAL_IN"
echo "Forwarding to:  $OUT"

exec ffmpeg -hide_banner -loglevel info \
    -f flv -listen 1 -i "$LOCAL_IN" \
    -c:v libx264 -preset veryfast -tune zerolatency -g 120 -sc_threshold 0 \
    -b:v 8M -maxrate 8M -bufsize 16M \
    -c:a aac -b:a 160k -ar 48000 -ac 2 \
    -flvflags no_duration_filesize -rtmp_live live \
    -f flv "$OUT"

