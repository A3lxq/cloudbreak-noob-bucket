#!/usr/bin/env bash
# remote-provision.sh — runs INSIDE the guest (invoked by provision.sh
# over SSH as ctfbuilder, with sudo). Native build: the box's own
# hand-rolled s3server.py run as a systemd service, no Docker anywhere
# -- a direct translation of this same box's own docker/entrypoint.sh
# (see ctf-orchestrator/boxes-src/cloudbreak-noob-bucket/docker/).
# Idempotent.
#
# Flags are STATIC (same convention as every other Halcyon-series VM):
# derived once from a fixed release secret at provisioning time, baked
# into this image -- not per-deployment-secret like the Docker build.
# Reuses the box's own real flags/generate_flags.py verbatim (scp'd in
# by provision.sh), so there's exactly one place the HMAC formula lives.
set -euo pipefail

: "${RELEASE_SECRET:?RELEASE_SECRET must be passed in (never hardcode it here -- this script is public)}"
export CTF_SECRET="$RELEASE_SECRET"
DEPLOY_PASSWORD="Fr3ight-Deploy-2024!"  # fixed/narrative -- discoverable via the leaked app-config.json, same for every team by design (matches the Docker build exactly)

flag() { python3 /tmp/generate_flags.py "$1"; }

echo "[*] Initializing Nimbus Freight Object Storage..."

echo "== nimbus-deploy account (also the SSH foothold, password reused from the leaked storage credential) =="
sudo id -u nimbus-deploy >/dev/null 2>&1 || sudo useradd -m -s /bin/bash nimbus-deploy
echo "nimbus-deploy:${DEPLOY_PASSWORD}" | sudo chpasswd

echo "== Seed content, flags substituted in place =="
sudo mkdir -p /data/public-assets/logs /data/nimbus-freight-backups /data/nimbus-freight-private

sudo tee /data/public-assets/welcome.txt >/dev/null <<EOF
====================================================================
NIMBUS FREIGHT -- Public Assets
====================================================================
This bucket hosts public marketing assets and static site content.
It's meant to be world-readable -- if you can read this, that part's
working as intended.

Recon flag: $(flag 1)

Engineering note: the deploy pipeline drops its logs in this same
bucket under logs/. Worth a look if you're poking around.
====================================================================
EOF

sudo tee /data/public-assets/README.md >/dev/null <<EOF
# Nimbus Freight -- public-assets bucket

Static site content and marketing assets for nimbusfreight.example.

Readme flag: $(flag 2)

Anything deploy-related lives under \`logs/\` in this same bucket.
EOF

sudo tee /data/public-assets/logs/deploy.log >/dev/null <<EOF
[deploy] 2026-11-01 03:14:02 build nimbus-freight-web@2.3.1 ok
[deploy] 2026-11-01 03:14:55 sync to public-assets ok
[deploy] 2026-11-01 03:15:10 sync to nimbus-freight-backups ok
[deploy] 2026-11-01 03:15:11 note: backups bucket isn't linked anywhere
         on the public site, just a naming convention everyone on the
         team already knows.

Deploy log flag: $(flag 3)
EOF

sudo tee /data/nimbus-freight-backups/README.txt >/dev/null <<EOF
Nimbus Freight -- deploy backups
=================================
Not linked from anywhere public, but never made private either.

Backups flag: $(flag 4)

See app-config.json if you need the deploy service's storage
credentials (nobody ever rotated them after the migration).
EOF

sudo tee /data/nimbus-freight-backups/app-config.json >/dev/null <<EOF
{
  "_comment": "deploy-service-config.json -- last synced before the migration",
  "_flag": "$(flag 5)",
  "storage": {
    "endpoint": "http://storage.nimbusfreight.internal:9000",
    "access_key": "nimbus-deploy-svc",
    "secret_key": "${DEPLOY_PASSWORD}",
    "note": "TODO: rotate before go-live. Nobody ever did. Also used for the deploy account's own SSH login on the storage host, against policy."
  }
}
EOF

sudo tee /data/nimbus-freight-private/memo.txt >/dev/null <<EOF
Internal memo -- storage admins only
======================================
If you can read this, your deploy-service credentials actually have
admin-level access. That was never supposed to happen.

Private flag: $(flag 6)

See employee_portal_creds.txt for the deploy account's login details.
EOF

sudo tee /data/nimbus-freight-private/employee_portal_creds.txt >/dev/null <<EOF
Deploy account -- SSH login
============================
username: nimbus-deploy
password: ${DEPLOY_PASSWORD}

Same password as the storage credentials above. We know, we know.

Flag: $(flag 7)
EOF

sudo chown -R nimbus-deploy:nimbus-deploy /data
sudo chmod -R a+rX /data

echo "== S3-compatible object storage server, as a systemd service =="
sudo mkdir -p /opt
sudo cp /tmp/s3server.py /opt/s3server.py
sudo tee /etc/systemd/system/nimbus-s3.service >/dev/null <<'EOF'
[Unit]
Description=Nimbus Freight Object Storage (hand-rolled S3-compatible server)
After=network.target

[Service]
ExecStart=/usr/bin/python3 /opt/s3server.py
Environment=S3_ACCESS_KEY=nimbus-deploy-svc
Restart=always
User=root

[Install]
WantedBy=multi-user.target
EOF
sudo systemctl daemon-reload
sudo systemctl enable --now nimbus-s3

echo "== nimbus-deploy's home: SSH foothold (flag 8) + privesc hint (flag 9) =="
HOME_DIR="/home/nimbus-deploy"
flag 8 | sudo tee "$HOME_DIR/user.txt" >/dev/null

sudo tee "$HOME_DIR/notes.txt" >/dev/null <<EOF
To-do:
- Stop reusing the storage credential as my own login password.
- Ops gave me passwordless sudo on 'tar' for pulling backup archives
  off this box without bugging anyone. Never got around to asking for
  anything narrower.
EOF
sudo chown -R nimbus-deploy:nimbus-deploy "$HOME_DIR"
sudo chmod 600 "$HOME_DIR/user.txt"
sudo chmod 644 "$HOME_DIR/notes.txt"

echo "== A root-only audit log, reachable via the 'tar' GTFOBins trick (flag 9) =="
sudo mkdir -p /var/backups
sudo tee /var/backups/storage_audit.log >/dev/null <<EOF
[audit] nimbus-deploy-svc credential still has root-equivalent MinIO access
[audit] rotation ticket opened, never closed

Flag 9: $(flag 9)
EOF
sudo chown root:root /var/backups/storage_audit.log
sudo chmod 600 /var/backups/storage_audit.log

echo "== sudoers: nimbus-deploy may run 'tar' as root, no password =="
echo "nimbus-deploy ALL=(ALL) NOPASSWD: /usr/bin/tar" | sudo tee /etc/sudoers.d/nimbus-deploy >/dev/null
sudo chmod 440 /etc/sudoers.d/nimbus-deploy

echo "== Final root flag (flag 10) =="
flag 10 | sudo tee /root/root.txt >/dev/null
sudo chmod 600 /root/root.txt

echo "== Enabling SSH password auth for nimbus-deploy only (everyone else stays key-only) =="
sudo tee /etc/ssh/sshd_config.d/90-nimbus-deploy-password-auth.conf >/dev/null <<'EOF'
Match User nimbus-deploy
    PasswordAuthentication yes
EOF
sudo chmod 644 /etc/ssh/sshd_config.d/90-nimbus-deploy-password-auth.conf
sudo sshd -t

echo "== Restarting services =="
# Same sshd socket-activation gotcha confirmed on earlier boxes: kill
# any stray listener before restarting, or roughly half of new
# connections can be served by a stale process running an old sshd_config.
sudo pkill -9 -f 'sshd: /usr/sbin/sshd -D \[listener\]' 2>/dev/null || true
sleep 1
sudo systemctl restart ssh
sudo systemctl enable ssh

echo "Done."
