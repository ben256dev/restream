module.exports = {
    apps: [
        {
            name: "kick",
            namespace: "restream",
            script: "./kick.sh",
            cwd: "/home/benjamin/restream",
            interpreter: "bash",
            autorestart: true,
            restart_delay: 2000
        },
        {
            name: "youtube",
            namespace: "restream",
            script: "./youtube.sh",
            cwd: "/home/benjamin/restream",
            interpreter: "bash",
            autorestart: true,
            restart_delay: 2000
        },
        {
            name: "twitch",
            namespace: "restream",
            script: "./twitch.sh",
            cwd: "/home/benjamin/restream",
            interpreter: "bash",
            autorestart: true,
            restart_delay: 2000
        }
    ]
};

