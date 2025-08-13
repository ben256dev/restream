# Restream

First, ensure your system and network meet minimum requirements. Restreaming with default settings may require up to **21 Mbps** of stable upload bandwidth (YouTube 8M + Twitch 6M + Kick 7M). See the end of this README to adjust bitrate for individual platforms.

## Install

The installation script will generate an nginx module for you and start it automatically. This will forward rtmp to the individual scripts.

```bash 
git clone git@github.com:ben256dev/restream.git
cd restream
sudo ./install.sh
```

## Usage

### 1. Environment File

You must make a ``.env`` file in the root of the repo containing the following information:

```env
NAME=obs

# Twitch
TWITCH_KEY=your_twitch_stream_key

# YouTube
YOUTUBE_KEY=your_youtube_stream_key

# Kick
KICK_URL=rtmp://fa.kick.com/app
KICK_KEY=your_kick_stream_key
```

### 2. OBS Stream Settings

- **Service**: ``Custom...``
- **Server**: ``rtmp://localhost/live`` (If the local PC restreams and is running OBS, use ``localhost``, otherwise use name of your server, i.e. ``rtmp://myserver.com/live``)
- **Stream Key**: ``obs`` unless you changed the ``NAME`` variable in ``.env``. (You may use whatever stream key you set there in that case)

### 3. Start Restreaming

Each of the platforms has a script that will be pushed to by nginx and sent to the final platform. To start restreaming for a platform, start the respective platform's script.

```bash
# provided platform scripts
youtube.sh
twitch.sh
kick.sh
```

### 4. Run all platform scripts manually or use PM2 with ecosystem file (reccomended)

In this step we either run each script manually or use PM2

To get PM2 either use npm or yarn to install (you will need to install one of these package managers first):

```bash
npm install pm2@latest -g
```

or

```bash
yarn global add pm2
```

Once pm2 is installed, you can run pm2 start with the ecosystem file:

```bash
pm2 start ecosystem.config.js
```

Here commands you will need:

- ``pm2 start restream`` *Starts* restream scripts for every platform
- ``pm2 stop restream`` *Stops* restream scripts for every platform
- ``pm2 start youtube # (youtube | twitch | kick)`` *Starts* restream scripts for individual platform (in this case, YouTube)
- ``pm2 stop youtube # (youtube | twitch | kick)`` *Stops* restream scripts for individual platform

Now you can see how much easier management of these scripts is with pm2.

### 5. Final usage instructions and recommendations

You likely want to first run ``pm2 start restream``, then hit "Start Streaming" in OBS. Consider adjusting the category on each platform before starting the restreaming process. To finish streaming, you must explicitly hit "End Stream" on YouTube's live streaming platform (this prevents errors). Next run ``pm2 stop restream`` to stop the livestream on all platforms. Finally, you can hit "Stop Streaming" on OBS to be 100% sure you have ended stream on all platforms.

## Adding / Removing Platforms

To add or remove platforms you must edit the nginx configuration inside the install.sh script:

```bash
# install.sh
...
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
	    # push rtmp://127.0.0.1:1939/facebook; <-- Add new platform

            push_reconnect 1s;
        }
    }
}
...
```

New platforms need an incremented / unique port number. You may also remove push lines to prevent restreaming to those platforms. Removing the corresponding script should not be necessary, however when adding platforms they will need their own added scripts to push to platforms. You may re-run ``install.sh`` at any time.

## Additional Settings / Recommended Bitrate

Without adjusting the scripts / bitrate for the platforms, you should default to a ``Output > Streaming > Video Bitrate`` of **8000 Kbps**. This will be enough for 1080p@60fps on each platform given your machine meet requirements for upload speed and processing power.

To adjust bitrate on individual platforms, you can make modifications to the corresponding script for that platform:

```bash
exec ffmpeg -hide_banner -loglevel info \
    -f flv -listen 1 -i "$LOCAL_IN" \
    -c:v libx264 -preset veryfast -tune zerolatency -g 120 -sc_threshold 0 \
    -b:v 8M -maxrate 8M -bufsize 16M \ # important line for bitrate setting
    -c:a aac -b:a 160k -ar 48000 -ac 2 \
    -flvflags no_duration_filesize -rtmp_live live \
    -f flv "$OUT"
```

Here is a breakdown of the relevant parameters to change:

- ``b:v 8M`` target video bitrate (here 8 megabits/sec)
- ``maxrate 8M`` max instantaneous bitrate allowed
- ``bufsize 16M`` size of rate control buffer (usually 2x maxrate)

Here is what that line looks line in the default ``twitch.sh`` script:

```bash
...
    -b:v 6M -maxrate 6M -bufsize 12M \
...
```

And for Kick:

```bash
...
    -b:v 5M -maxrate 5M -bufsize 10M \
...
```

The default values are based on the "expected" bitrate for the individual platforms.
