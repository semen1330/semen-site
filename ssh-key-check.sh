#!/bin/bash
# Диагностика входа по ключу: права, отпечатки, настройки sshd, логи.
set -u

echo "=== home dir perms ==="
sudo ls -ld /home/semen

echo "=== .ssh dir ==="
sudo ls -la /home/semen/.ssh 2>&1 || echo "(no .ssh dir)"

echo "=== authorized_keys fingerprints ==="
if sudo test -f /home/semen/.ssh/authorized_keys; then
  sudo ssh-keygen -lf /home/semen/.ssh/authorized_keys 2>&1
  echo -n "lines: "; sudo wc -l < /home/semen/.ssh/authorized_keys
else
  echo "NO authorized_keys FILE"
fi

echo "=== effective sshd settings ==="
sudo sshd -T 2>/dev/null | grep -E "^(pubkeyauthentication|authorizedkeysfile|permitrootlogin|passwordauthentication|pubkeyacceptedalgorithms|usedns)"

echo "=== last ssh log lines ==="
sudo journalctl -u ssh -n 25 --no-pager 2>/dev/null | tail -15
