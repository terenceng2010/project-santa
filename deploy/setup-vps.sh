#!/bin/bash
# One-time setup of a fresh Ubuntu 24.04 VPS. From your PC:
#   scp -r deploy you@your-vps:
#   ssh you@your-vps "sudo bash deploy/setup-vps.sh game.example.com ABCD"
# The domain must already point at the VPS (an A record). The join code is optional.
set -euo pipefail
DOMAIN=${1:?usage: setup-vps.sh <domain> [join-code]}
CODE=${2:-}
GODOT_VERSION=4.7.2
HERE=$(cd "$(dirname "$0")" && pwd)

apt-get update
apt-get install -y caddy unzip curl ufw

id santa >/dev/null 2>&1 || useradd --system --home /opt/project-santa/home --shell /usr/sbin/nologin santa
mkdir -p /opt/project-santa/server /opt/project-santa/web /opt/project-santa/home
chown santa:santa /opt/project-santa/home

# The server runs the exported .pck on the plain Godot binary, so no export templates are needed.
# This must be the same Godot version the PC exports with.
if [ ! -x /opt/project-santa/godot ]; then
	curl -fsSL -o /tmp/godot.zip "https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}-stable/Godot_v${GODOT_VERSION}-stable_linux.x86_64.zip"
	unzip -o /tmp/godot.zip -d /tmp/godot-dl
	mv /tmp/godot-dl/Godot_v${GODOT_VERSION}-stable_linux.x86_64 /opt/project-santa/godot
	chmod +x /opt/project-santa/godot
	rm -rf /tmp/godot.zip /tmp/godot-dl
fi

cat > /etc/project-santa.env <<ENV
SANTA_JOIN_CODE=${CODE}
SANTA_PUBLIC_URL=https://${DOMAIN}
ENV

sed "s/game.example.com/${DOMAIN}/" "$HERE/Caddyfile" > /etc/caddy/Caddyfile
install -m 644 "$HERE/project-santa.service" /etc/systemd/system/project-santa.service
install -m 755 "$HERE/install-update.sh" /opt/project-santa/install-update.sh

# Only SSH and the web ports are open; the game port stays private behind Caddy.
ufw allow OpenSSH
ufw allow 80/tcp
ufw allow 443/tcp
ufw --force enable

systemctl daemon-reload
systemctl enable project-santa
systemctl reload caddy || systemctl restart caddy
echo "Done. Now run deploy/deploy.ps1 on your PC to upload the game."
