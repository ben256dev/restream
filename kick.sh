#!/usr/bin/env bash
set -euo pipefail

# loads KICK_URL and KICK_KEY (e.g., KICK_URL=rtmps://.../app)
set -a; . "./.env"; set +a

# Local ingest FFmpeg will accept and forward to Kick:
LOCAL_IN="rtmp://127.0.0.1:1936/kick"

echo "Listening on:   $LOCAL_IN"
echo "Forwarding to:  ${KICK_URL}/${KICK_KEY}"

# FFmpeg acts as a tiny RTMP server (-listen 1) and forwards to RTMPS
exec ffmpeg -hide_banner -loglevel info \
    -f flv -listen 1 -i "$LOCAL_IN" \
    -c copy -flvflags no_duration_filesize -rtmp_live live \
    -f flv "${KICK_URL}/${KICK_KEY}"

