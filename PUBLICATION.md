# Публикация сайта (Windows)

Сервер: **185.161.66.172**, пользователь `semen`. Ключ уже лежит на компьютере
(`C:\Users\<ты>\.ssh\id_ed25519`), поэтому пароль не спрашивается.

## Одна команда

```powershell
scp index.html semen@185.161.66.172:/var/www/semen/
```

Если менял ещё и стили/картинки:

```powershell
scp index.html styles.css semen@185.161.66.172:/var/www/semen/
scp -r assets semen@185.161.66.172:/var/www/semen/
```

## Проверка

Открой http://185.161.66.172/ — если видишь старую версию, нажми Ctrl+F5.

## Сохранить в истории (git на сервере)

```powershell
ssh semen@185.161.66.172 "cd /var/www/semen && git add -A && git commit -m 'правки'"
ssh semen@185.161.66.172 "cd /var/www/semen && git log --oneline"
```

## Если ssh просит пароль

Значит ключ не подхватился. Проверь, что файл лежит по пути
`C:\Users\<ты>\.ssh\id_ed25519` (без расширения), и права:

```powershell
icacls "$env:USERPROFILE\.ssh\id_ed25519" /inheritance:r /grant:r "$($env:USERNAME):(R)"
```
