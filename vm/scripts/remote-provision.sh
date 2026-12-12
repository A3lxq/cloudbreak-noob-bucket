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

sudo tee /data/public-assets/index.html >/dev/null <<'EOF'
<!doctype html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Nimbus Freight &mdash; Logistics, Tracked</title>
  <link rel="stylesheet" href="style.css">
</head>
<body>
  <header class="site-header">
    <div class="header-inner">
      <span class="brand">Nimbus Freight</span>
      <span class="tag">nimbusfreight.example</span>
    </div>
  </header>
  <main>
    <h1>Logistics, tracked end to end</h1>
    <p class="meta">Real-time shipment visibility for freight operators who've
    outgrown spreadsheets.</p>
    <div class="card">
      <p>This static site is served straight out of our own object storage
      &mdash; the same bucket our deploy pipeline publishes to. If you can
      read this, the bucket's public-read policy is working as intended.</p>
    </div>
    <h2>Status</h2>
    <table class="ops-table">
      <tr><th>Service</th><th>Status</th></tr>
      <tr><td>Marketing site (this bucket)</td><td><span class="pill pill-ok">operational</span></td></tr>
      <tr><td>Deploy pipeline</td><td><span class="pill pill-ok">operational</span></td></tr>
      <tr><td>Customer portal</td><td><span class="pill pill-warn">degraded</span></td></tr>
    </table>
  </main>
</body>
</html>
EOF

sudo tee /data/public-assets/style.css >/dev/null <<'EOF'
:root {
  --bg: #f5f6f8;
  --surface: #ffffff;
  --border: #dde1e6;
  --text: #22272e;
  --text-muted: #5c6670;
  --brand: #3a5a7a;
  --brand-dark: #2c4560;
  --ok-bg: #e5f3e8; --ok-fg: #1f7a3d;
  --warn-bg: #fdf1dc; --warn-fg: #9a6400;
  --err-bg: #fbe7e7; --err-fg: #b3261e;
  --radius: 6px;
}
* { box-sizing: border-box; }
body {
  margin: 0;
  background: var(--bg);
  color: var(--text);
  font-family: system-ui, -apple-system, "Segoe UI", Helvetica, Arial, sans-serif;
  font-size: 14px;
  line-height: 1.55;
}
a { color: var(--brand); text-decoration: none; }
a:hover { text-decoration: underline; }
header.site-header { background: var(--brand); color: #fff; padding: 14px 24px; }
header.site-header .header-inner { max-width: 860px; margin: 0 auto; display: flex; align-items: center; gap: 10px; }
header.site-header .brand { font-weight: 700; font-size: 16px; color: #fff; }
header.site-header .brand::before {
  content: ""; display: inline-block; width: 18px; height: 18px; margin-right: 8px;
  border-radius: 4px; background: linear-gradient(135deg, #ffffff88, #ffffff22); vertical-align: -3px;
}
header.site-header .tag { font-size: 12px; color: #d7e2ec; margin-left: auto; }
main { max-width: 860px; margin: 32px auto; padding: 0 24px; }
h1 { font-size: 22px; margin: 0 0 6px; }
h2 { font-size: 15px; margin: 24px 0 8px; }
.meta { color: var(--text-muted); margin: 0 0 18px; }
.card { background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); padding: 16px 20px; margin-bottom: 16px; }
table.ops-table { width: 100%; border-collapse: collapse; background: var(--surface); border: 1px solid var(--border); border-radius: var(--radius); overflow: hidden; }
table.ops-table th, table.ops-table td { text-align: left; padding: 10px 14px; border-bottom: 1px solid var(--border); font-size: 13px; }
table.ops-table th { color: var(--text-muted); font-weight: 600; background: #f0f2f5; }
table.ops-table tr:last-child td { border-bottom: none; }
.pill { display: inline-block; padding: 2px 10px; border-radius: 999px; font-size: 12px; font-weight: 600; }
.pill-ok { background: var(--ok-bg); color: var(--ok-fg); }
.pill-warn { background: var(--warn-bg); color: var(--warn-fg); }
.pill-err { background: var(--err-bg); color: var(--err-fg); }
code { background: #eef0f3; border-radius: 4px; padding: 2px 6px; font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 12.5px; }
pre { background: #eef0f3; border: 1px solid var(--border); border-radius: var(--radius); padding: 12px 14px; overflow-x: auto; white-space: pre-wrap; word-break: break-word; font-family: ui-monospace, SFMono-Regular, Menlo, Consolas, monospace; font-size: 12.5px; }
ul.file-list, ul.link-list { list-style: none; margin: 0; padding: 0; }
ul.file-list li, ul.link-list li { display: flex; justify-content: space-between; align-items: center; padding: 10px 0; border-bottom: 1px solid var(--border); }
ul.file-list li:last-child, ul.link-list li:last-child { border-bottom: none; }
.desc { color: var(--text-muted); font-size: 13px; }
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
