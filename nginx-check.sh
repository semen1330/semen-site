#!/bin/bash
# Р”РёР°РіРЅРѕСЃС‚РёРєР° nginx: РіРґРµ РѕРїСЂРµРґРµР»РµРЅС‹ server/root Рё РµСЃС‚СЊ Р»Рё error_page.
set -u
echo "=== tree ==="
sudo ls -la /etc/nginx/sites-enabled/ /etc/nginx/sites-available/ /etc/nginx/conf.d/
echo
echo "=== root refs (follow symlinks) ==="
sudo grep -Rn "root" /etc/nginx/ | head -20
echo
echo "=== error_page refs (follow symlinks) ==="
sudo grep -Rn "error_page" /etc/nginx/ || echo "(none)"
echo
echo "=== nginx -T filtered ==="
sudo nginx -T 2>/dev/null | grep -nE "server_name|listen |root |error_page|include " | head -60
