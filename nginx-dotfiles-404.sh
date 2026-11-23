#!/bin/bash
# Меняет deny all на return 404 в блоке location ~ /\. (скрытие dot-файлов).
# Безопасность: бэкап, проверка замены, nginx -t, откат при ошибке.
set -u

CONF=/etc/nginx/sites-available/semen

if [ ! -f "$CONF" ]; then
  echo "ABORT: $CONF not found"
  exit 1
fi

echo "=== before ==="
sudo cat "$CONF"

if sudo grep -q "return 404;" "$CONF" && ! sudo grep -q "deny all;" "$CONF"; then
  echo "ALREADY DONE - nothing to change"
  exit 0
fi

if ! sudo grep -q "deny all;" "$CONF"; then
  echo "ABORT: 'deny all;' not found, nothing to replace"
  exit 1
fi

BAK="$CONF.bak-$(date +%Y%m%d-%H%M%S)"
sudo cp -a "$CONF" "$BAK"
echo "backup: $BAK"

sudo sed -i 's/^[[:space:]]*deny all;[[:space:]]*$/    return 404;/' "$CONF"

if sudo grep -q "deny all;" "$CONF"; then
  echo "REPLACE FAILED - 'deny all;' still present, restoring"
  sudo cp -a "$BAK" "$CONF"
  exit 1
fi

if ! sudo grep -q "return 404;" "$CONF"; then
  echo "REPLACE FAILED - no 'return 404;', restoring"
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
