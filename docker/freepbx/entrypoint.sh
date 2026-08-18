#!/usr/bin/env bash
set -Eeuo pipefail

: "${DB_HOST:=mariadb}"
: "${DB_NAME:=asterisk}"
: "${DB_CDR_NAME:=asteriskcdrdb}"
: "${DB_USER:=asterisk}"
: "${DB_PASS:?DB_PASS es obligatorio}"

log() {
  printf '[freepbx-init] %s\n' "$*"
}

ensure_cli_links() {
  local cli_name target_path
  for cli_name in fwconsole amportal; do
    target_path="/var/lib/asterisk/bin/${cli_name}"
    if [[ -e "$target_path" ]]; then
      ln -sfn "$target_path" "/usr/sbin/${cli_name}"
    fi
  done
}

wait_for_database() {
  local attempt
  for attempt in $(seq 1 120); do
    if mariadb-admin ping --host="$DB_HOST" --user="$DB_USER" --password="$DB_PASS" --silent >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "MariaDB no respondió después de 240 segundos"
  return 1
}

wait_for_asterisk() {
  local attempt
  for attempt in $(seq 1 60); do
    if asterisk -rx 'core show version' >/dev/null 2>&1; then
      return 0
    fi
    sleep 2
  done
  log "Asterisk no respondió después de 120 segundos"
  return 1
}

log "Esperando a MariaDB en ${DB_HOST}"
wait_for_database

ensure_cli_links

/usr/sbin/cron &
service postfix start
/usr/local/src/freepbx/start_asterisk start &
wait_for_asterisk

if [[ ! -f /etc/freepbx-lab-installed ]]; then
  if [[ -f /var/www/html/admin/bootstrap.php ]] && [[ -x /var/lib/asterisk/bin/fwconsole ]]; then
    log "Se detectó una instalación persistida; reparando marcadores y enlaces"
  else
    log "Ejecutando instalación inicial de FreePBX"
    cd /usr/local/src/freepbx
    php install -n \
      --dbhost="$DB_HOST" \
      --dbname="$DB_NAME" \
      --cdrdbname="$DB_CDR_NAME" \
      --dbuser="$DB_USER" \
      --dbpass="$DB_PASS"
  fi
  touch /etc/freepbx-lab-installed
fi

ensure_cli_links
log "Iniciando Apache en primer plano"
exec apache2ctl -D FOREGROUND
