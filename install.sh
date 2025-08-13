#!/usr/bin/env bash
set -euo pipefail

ENV_FILE="$(pwd)/.env"
NGINX_RTMP_CONF="/etc/nginx/rtmp.conf"
KICK_SCRIPT="/usr/local/bin/kick-relay.sh"

echo "[*] Installing dependencies..."
sudo apt-get update -qq
sudo apt-get install -y nginx libnginx-mod-rtmp ffmpeg

if [[ ! -f "$ENV_FILE" ]]; then
    echo "[!] Missing $ENV_FILE"
    echo "Create it with:"
    echo "TWITCH_KEY=..."
    echo "YOUTUBE_KEY=..."
    echo "KICK_URL=rtmps://fa.playback.live-video.net/api/video"
    echo "KICK_KEY=..."
    exit 1
fi

set -a
. "$ENV_FILE"
set +a

echo "[*] Writing Nginx RTMP config to $NGINX_RTMP_CONF..."
sudo tee "$NGINX_RTMP_CONF" >/dev/null <<EOF
error_log /var/log/nginx/rtmp-error.log notice;

rtmp {
    server {
        listen 1935;
        chunk_size 4096;

        application live {
            live on;
            record off;

            push rtmp://127.0.0.1:1936/twitch;
            push rtmp://127.0.0.1:1937/youtube;
            push rtmp://127.0.0.1:1938/kick;

            push_reconnect 1s;
        }
    }
}
EOF

if ! grep -q "rtmp.conf" /etc/nginx/nginx.conf; then
    echo "[*] Adding RTMP include to /etc/nginx/nginx.conf..."
    sudo sed -i '/^http {/i include /etc/nginx/rtmp.conf;' /etc/nginx/nginx.conf
fi

echo "[*] Reloading Nginx..."
sudo nginx -t
sudo systemctl restart nginx

if pgrep -f "$KICK_SCRIPT" >/dev/null; then
    echo "[*] Stopping old Kick relay..."
    sudo pkill -f "$KICK_SCRIPT"
fi
sudo lsof -ti :1936 | xargs -r sudo kill -9

echo "[+] Install/Reload complete. OBS should point to rtmp://<server_ip>:1935/live"
