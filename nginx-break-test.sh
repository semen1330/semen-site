#!/bin/bash
# Учебный тест: ломаем живой конфиг, проверяем nginx -t, восстанавливаем.
# ВАЖНО: reload не делается, поэтому работающий nginx продолжает обслуживать сайт.
set -u

CONF=/etc/nginx/sites-available/semen
TS=$(date +%Y%m%d-%H%M%S)
BAK="$CONF.bak-$TS"

echo "=== 1. backup ==="
sudo cp -a "$CONF" "$BAK" || { echo "BACKUP FAILED"; exit 1; }
echo "backup: $BAK"

echo "=== 2. break live config ==="
sudo sed -i 's/^\([[:space:]]*listen 80 default_server\);$/\1/' "$CONF"
echo -n "line 2 now: "
sudo sed -n '2p' "$CONF"

if sudo grep -q "listen 80 default_server;" "$CONF"; then
  echo "ABORT: semicolon still present, restoring"
  sudo cp -a "$BAK" "$CONF"
  exit 1
fi

echo "=== 3. nginx -t (EXPECTED TO FAIL) ==="
sudo nginx -t 2>&1
echo "nginx -t exit code: $?"

echo "=== 4. site still serving? ==="
curl -s -o /dev/null -w "http code: %{http_code}\n" http://127.0.0.1/

echo "=== 5. restore ==="
sudo cp -a "$BAK" "$CONF"
echo -n "line 2 now: "
sudo sed -n '2p' "$CONF"

echo "=== 6. nginx -t (EXPECTED OK) ==="
sudo nginx -t 2>&1
echo "nginx -t exit code: $?"

echo "=== 7. final site check ==="
curl -s -o /dev/null -w "http code: %{http_code}\n" http://127.0.0.1/
