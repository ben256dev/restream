#!/usr/bin/env bash
set -euo pipefail

# ----------------------
# CONFIG
# ----------------------
# Location of env file with keys
ENV_FILE="$(pwd)/.env"

# Nginx config location
NGINX_RTMP_CONF="/etc/nginx/rtmp.conf"

# Kick relay script location
KICK_SCRIPT="/usr/local/bin/kick-relay.sh"

# ----------------------
# Install deps
# ----------------------
echo "[*] Installing dependencies..."
sudo apt-get update -qq
sudo apt-get install -y nginx libnginx-mod-rtmp ffmpeg

# ----------------------
# Ensure env file exists
# ----------------------
if [[ ! -f "$ENV_FILE" ]]; then
    echo "[!] Missing $ENV_FILE"
    echo "Create it with:"
    echo "TWITCH_KEY=..."
    echo "YOUTUBE_KEY=..."
    echo "KICK_URL=rtmps://fa.playback.live-video.net/api/video"
    echo "KICK_KEY=..."
    exit 1
fi

# ----------------------
# Load env vars
# ----------------------
set -a
. "$ENV_FILE"
set +a

# ----------------------
# Write Nginx RTMP config
# ----------------------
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

            # External platforms
            push rtmp://live.twitch.tv/app/${TWITCH_KEY};
            push rtmp://a.rtmp.youtube.com/live2/${YOUTUBE_KEY};

            # Local Kick relay
            push rtmp://127.0.0.1:1936/kick;

            push_reconnect 1s;
        }
    }
}
EOF

# ----------------------
# Include in nginx.conf if missing
# ----------------------
if ! grep -q "rtmp.conf" /etc/nginx/nginx.conf; then
    echo "[*] Adding RTMP include to /etc/nginx/nginx.conf..."
    sudo sed -i '/^http {/i include /etc/nginx/rtmp.conf;' /etc/nginx/nginx.conf
fi

# ----------------------
# Reload Nginx
# ----------------------
echo "[*] Reloading Nginx..."
sudo nginx -t
sudo systemctl restart nginx

# ----------------------
# Write Kick relay script
# ----------------------
echo "[*] Writing Kick relay script to $KICK_SCRIPT..."
sudo tee "$KICK_SCRIPT" >/dev/null <<'EOF'
#!/usr/bin/env bash
set -euo pipefail

ENV_FILE="$(pwd)/.env"
set -a; . "$ENV_FILE"; set +a

LOCAL_IN="rtmp://127.0.0.1:1936/kick"

echo "Listening on:   $LOCAL_IN"
echo "Forwarding to:  ${KICK_URL}/${KICK_KEY}"

exec ffmpeg -hide_banner -loglevel info \
    -f flv -listen 1 -i "$LOCAL_IN" \
    -c copy -flvflags no_duration_filesize -rtmp_live live \
    -f flv "${KICK_URL}/${KICK_KEY}"
EOF

sudo chmod +x "$KICK_SCRIPT"

# ----------------------
# Kill old relay if running
# ----------------------
if pgrep -f "$KICK_SCRIPT" >/dev/null; then
    echo "[*] Stopping old Kick relay..."
    sudo pkill -f "$KICK_SCRIPT"
fi

# ----------------------
# Start Kick relay
# ----------------------
echo "[*] Starting Kick relay..."
nohup "$KICK_SCRIPT" >/var/log/kick-relay.log 2>&1 &

echo "[+] Install/Reload complete. OBS should point to rtmp://<server_ip>:1935/live"

