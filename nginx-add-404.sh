#!/bin/bash
# Добавляет error_page 404 /404.html в server-блок сайта.
# Безопасность: бэкап, проверка вставки, nginx -t, откат при ошибке.
set -u

CONF=/etc/nginx/sites-available/semen

if [ ! -f "$CONF" ]; then
  echo "ABORT: $CONF not found"
  exit 1
fi

echo "=== before ==="
sudo cat "$CONF"

if sudo grep -q "error_page[[:space:]]*404" "$CONF"; then
  echo "ALREADY PRESENT - nothing to do"
  exit 0
fi

BAK="$CONF.bak-$(date +%Y%m%d-%H%M%S)"
sudo cp -a "$CONF" "$BAK"
echo "backup: $BAK"

sudo sed -i '/^[[:space:]]*root[[:space:]]*\/var\/www\/semen;/s/$/\n    error_page 404 \/404.html;/' "$CONF"

if ! sudo grep -q "error_page 404 /404.html" "$CONF"; then
  echo "INSERT FAILED - restoring backup"
  sudo cp -a "$BAK" "$CONF"
  exit 1
fi

echo "=== after ==="
sudo cat "$CONF"
echo "=== diff ==="
sudo diff -u "$BAK" "$CONF"

echo "=== nginx -t ==="
if sudo nginx -t; then
  sudo systemctl reload nginx && echo "RELOADED OK"
else
  echo "TEST FAILED - restoring backup"
  sudo cp -a "$BAK" "$CONF"
  exit 1
fi
