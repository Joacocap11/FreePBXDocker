#!/usr/bin/env bash
set -e

project_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$project_dir"

if [[ ! -f .env ]]; then
  echo "Falta .env. Ejecutá: cp .env.example .env" >&2
  exit 1
fi

set -a
# shellcheck disable=SC1091
source .env
set +a

: "${FREEPBX_HOST_ADDRESS:?Definí FREEPBX_HOST_ADDRESS en .env}"
: "${FREEPBX_LOCAL_NET:?Definí FREEPBX_LOCAL_NET en .env}"
: "${RTP_PORT_START:?Definí RTP_PORT_START en .env}"
: "${RTP_PORT_END:?Definí RTP_PORT_END en .env}"

if [[ ! "$FREEPBX_LOCAL_NET" =~ ^([0-9]{1,3}\.){3}[0-9]{1,3}/[0-9]{1,2}$ ]]; then
  echo "FREEPBX_LOCAL_NET debe usar formato CIDR, por ejemplo 172.30.0.0/24" >&2
  exit 1
fi

local_net_address="${FREEPBX_LOCAL_NET%/*}"
local_net_mask="${FREEPBX_LOCAL_NET#*/}"

docker compose exec -T \
  -e LAB_EXTERNAL_ADDRESS="$FREEPBX_HOST_ADDRESS" \
  -e LAB_LOCAL_NET_ADDRESS="$local_net_address" \
  -e LAB_LOCAL_NET_MASK="$local_net_mask" \
  -e LAB_RTP_START="$RTP_PORT_START" \
  -e LAB_RTP_END="$RTP_PORT_END" \
  freepbx php -r '
    require "/etc/freepbx.conf";
    $sipsettings = \FreePBX::create()->Sipsettings;
    $sipsettings->setConfig("externip", getenv("LAB_EXTERNAL_ADDRESS"));
    $sipsettings->setConfig("localnets", [[
      "net" => getenv("LAB_LOCAL_NET_ADDRESS"),
      "mask" => getenv("LAB_LOCAL_NET_MASK"),
    ]]);
    $sipsettings->setConfig("rtpstart", getenv("LAB_RTP_START"));
    $sipsettings->setConfig("rtpend", getenv("LAB_RTP_END"));
  '

docker compose exec -T freepbx fwconsole reload
echo "FreePBX configurado: external=${FREEPBX_HOST_ADDRESS}, localnet=${FREEPBX_LOCAL_NET}, RTP=${RTP_PORT_START}-${RTP_PORT_END}"
