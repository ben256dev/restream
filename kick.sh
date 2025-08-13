#!/usr/bin/env bash
set -euo pipefail

# use repo .env reliably (instead of $(pwd))
ENV_FILE="$(cd "$(dirname "$0")" && pwd)/.env"
set -a; . "$ENV_FILE"; set +a

LOCAL_IN="rtmp://127.0.0.1:1938/kick"
OUT="${KICK_URL}/${KICK_KEY}"   # e.g. rtmp://fa.kick.com/app/<key>

echo "Listening on:   $LOCAL_IN"
echo "Forwarding to:  $OUT"

exec ffmpeg -hide_banner -loglevel info \
    -f flv -listen 1 -i "$LOCAL_IN" \
    -c:v libx264 -preset veryfast -tune zerolatency -g 120 -sc_threshold 0 \
    -b:v 5M -maxrate 5M -bufsize 10M \
    -c:a aac -b:a 128k -ar 48000 -ac 2 \
    -flvflags no_duration_filesize -rtmp_live live \
    -f flv "$OUT"

