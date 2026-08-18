#!/usr/bin/env bash
set -Eeuo pipefail

: "${MYSQL_CDR_DATABASE:=asteriskcdrdb}"
: "${MYSQL_USER:=asterisk}"

identifier_pattern='^[A-Za-z0-9_]+$'
if [[ ! "$MYSQL_CDR_DATABASE" =~ $identifier_pattern ]] || [[ ! "$MYSQL_USER" =~ $identifier_pattern ]]; then
  echo "MYSQL_CDR_DATABASE y MYSQL_USER solo pueden contener letras, números y guion bajo" >&2
  exit 1
fi

mariadb --protocol=socket --user=root --password="$MYSQL_ROOT_PASSWORD" <<SQL
CREATE DATABASE IF NOT EXISTS \`${MYSQL_CDR_DATABASE}\`;
GRANT ALL PRIVILEGES ON \`${MYSQL_CDR_DATABASE}\`.* TO '${MYSQL_USER}'@'%';
FLUSH PRIVILEGES;
SQL
