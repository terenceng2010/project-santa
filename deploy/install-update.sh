#!/bin/bash
# Runs on the VPS (deploy.ps1 calls it with sudo): installs the uploaded build and restarts the server.
set -euo pipefail
cd /opt/project-santa
rm -rf web.new && mkdir web.new
tar -xzf /tmp/santa-web.tgz -C web.new
rm -rf web.old
[ -d web ] && mv web web.old
mv web.new web
install -m 644 /tmp/ProjectSanta.pck server/ProjectSanta.pck
rm -f /tmp/santa-web.tgz /tmp/ProjectSanta.pck
systemctl restart project-santa
sleep 2
systemctl --no-pager --lines 5 status project-santa
