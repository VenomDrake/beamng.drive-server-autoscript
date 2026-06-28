#!/usr/bin/env bash
source <(curl -fsSL https://raw.githubusercontent.com/community-scripts/ProxmoxVE/main/misc/build.func)
set -Eeuo pipefail

APP="BeamNG.drive BeamMP"
var_tags="${var_tags:-game;beamng;beammp;server}"
var_cpu="${var_cpu:-2}"
var_ram="${var_ram:-4096}"
var_disk="${var_disk:-20}"
var_os="${var_os:-ubuntu}"
var_version="${var_version:-22.04}"
var_arm64="${var_arm64:-no}"
var_unprivileged="${var_unprivileged:-1}"
var_hostname="${var_hostname:-beammp}"

msg() { echo -e "\033[1;34m[INFO]\033[0m $*"; }
ok() { echo -e "\033[1;32m[OK]\033[0m $*"; }
err() { echo -e "\033[1;31m[ERROR]\033[0m $*"; }
run_msg_info() { if declare -F msg_info >/dev/null; then msg_info "$@"; else msg "$@"; fi; }
run_msg_ok() { if declare -F msg_ok >/dev/null; then msg_ok "$@"; else ok "$@"; fi; }
run_msg_error() { if declare -F msg_error >/dev/null; then msg_error "$@"; else err "$@"; fi; }

install_beammp() {
  run_msg_info "Installing BeamMP Server inside LXC"
  pct exec "$CTID" -- bash -s <<'CONTAINER_EOF'
set -Eeuo pipefail
export DEBIAN_FRONTEND=noninteractive

apt-get update
apt-get install -y --no-install-recommends \
  ca-certificates curl wget sudo gnupg software-properties-common \
  bzip2 gzip unzip tar jq git liblua5.3-0 libssl3 cron

if ! id -u beammp >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash beammp
fi

install -d -o beammp -g beammp /opt/beammp
cat >/usr/local/bin/beammp-update <<'UPDATE_EOF'
#!/usr/bin/env bash
set -Eeuo pipefail
REPO="${BEAMMP_REPO:-Hairmivelocity/beammp-server}"
FALLBACK_REPO="BeamMP/BeamMP-Server"
INSTALL_DIR="/opt/beammp"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

pick_asset() {
  local repo="$1"
  local api="https://api.github.com/repos/${repo}/releases/latest"
  curl -fsSL "$api" | jq -r '.assets[]?.browser_download_url' | \
    grep -E 'BeamMP-Server\.(ubuntu\.22\.04|debian\.(11|12)|linux).*x86_64$|BeamMP-Server\.debian\.11\.x86_64$' | head -n1
}

url="$(pick_asset "$REPO" || true)"
if [[ -z "${url}" && "$REPO" != "$FALLBACK_REPO" ]]; then
  url="$(pick_asset "$FALLBACK_REPO" || true)"
fi
if [[ -z "${url}" ]]; then
  echo "No compatible BeamMP Server release asset found" >&2
  exit 1
fi

curl -fL "$url" -o "${TMP_DIR}/BeamMP-Server"
install -m 0755 -o beammp -g beammp "${TMP_DIR}/BeamMP-Server" "${INSTALL_DIR}/BeamMP-Server"
UPDATE_EOF
chmod +x /usr/local/bin/beammp-update

/usr/local/bin/beammp-update

if [[ ! -f /opt/beammp/ServerConfig.toml ]]; then
  cat >/opt/beammp/ServerConfig.toml <<'CONFIG_EOF'
[General]
Name = "BeamMP Proxmox Server"
Description = "BeamMP server installed with Proxmox VE helper script"
Tags = "Freeroam"
MaxCars = 1
MaxPlayers = 8
Map = "/levels/gridmap_v2/info.json"
Port = 30814
Private = false
Debug = false
AuthKey = ""
CONFIG_EOF
  chown beammp:beammp /opt/beammp/ServerConfig.toml
  chmod 0640 /opt/beammp/ServerConfig.toml
fi

cat >/etc/systemd/system/beammp.service <<'SERVICE_EOF'
[Unit]
Description=BeamMP Server for BeamNG.drive
Wants=network-online.target
After=network-online.target

[Service]
Type=simple
User=beammp
Group=beammp
WorkingDirectory=/opt/beammp
ExecStart=/opt/beammp/BeamMP-Server
Restart=on-failure
RestartSec=10

[Install]
WantedBy=multi-user.target
SERVICE_EOF

cat >/etc/cron.d/beammp-server <<'CRON_EOF'
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
30 4 * * * root /usr/local/bin/beammp-update && systemctl restart beammp.service >/var/log/beammp-update.log 2>&1
*/5 * * * * root systemctl is-active --quiet beammp.service || systemctl start beammp.service
CRON_EOF
chmod 0644 /etc/cron.d/beammp-server

systemctl daemon-reload
systemctl enable --now cron
systemctl enable --now beammp.service
CONTAINER_EOF
  run_msg_ok "Installed BeamMP Server"
}

print_summary() {
  local ip
  ip="$(pct exec "$CTID" -- hostname -I 2>/dev/null | awk '{print $1}' || true)"
  cat <<EOF_SUMMARY

BeamMP Server installation complete.
Container IP: ${ip:-unknown}

Open/forward these ports on your router/firewall:
  - 30814/tcp
  - 30814/udp

Useful commands:
  pct exec $CTID -- systemctl status beammp.service
  pct exec $CTID -- journalctl -u beammp.service -f
  pct exec $CTID -- sudo -u beammp nano /opt/beammp/ServerConfig.toml
  pct exec $CTID -- systemctl restart beammp.service
  pct exec $CTID -- /usr/local/bin/beammp-update

Important: edit /opt/beammp/ServerConfig.toml and set AuthKey with a key from https://beammp.com/keymaster, then restart beammp.service.
EOF_SUMMARY
}

description() {
  echo "Creates an Ubuntu LXC container for a BeamNG.drive BeamMP dedicated server."
}

header_info "$APP"
variables
color
catch_errors
start
build_container
install_beammp
print_summary
