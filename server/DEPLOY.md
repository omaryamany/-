# نشر سيرفر مُرتِّل على Contabo (جنب ميزان برو)

السيرفر فيه حاجتين في Docker:
- **api**: الختمة الجماعية، وجلسات التسميع، ولوحة التحكم. بيسمع على `127.0.0.1:8090`.
- **livekit**: الصوت المباشر. بيسمع على `127.0.0.1:7880`، والصوت نفسه على بورت TCP 7881 وUDP من 50000 لـ50200.

ميزان برو مش هيتلمس. الـNginx الموجود بيوصّل دومينين جداد للخدمتين.

## ١. مرة واحدة على السيرفر
```bash
# Docker (لو مش متسطّب)
curl -fsSL https://get.docker.com | sh
sudo mkdir -p /opt/murattil-server && sudo chown $USER /opt/murattil-server
# افتح بورتات الصوت
sudo ufw allow 7881/tcp && sudo ufw allow 50000:50200/udp
```

## ٢. الدومينات (A record على IP السيرفر)
- `api.<دومينك>` للـAPI ولوحة التحكم
- `live.<دومينك>` لـLiveKit

## ٣. الإعدادات (على السيرفر في /opt/murattil-server)
```bash
cp .env.example .env && cp livekit.yaml.example livekit.yaml
# اعمل مفتاح وسر عشوائيين:
echo "KEY=$(openssl rand -hex 8)  SECRET=$(openssl rand -hex 32)  ADMIN_SECRET=$(openssl rand -hex 32)"
```
حط نفس KEY وSECRET في `.env` وفي `livekit.yaml`. وفي `.env` كمان:
- `LIVEKIT_URL=wss://live.<دومينك>`
- `ADMIN_PASSWORD` كلمة سر قوية للوحة التحكم

## ٤. Nginx (ملف جديد، من غير ما نلمس ملف ميزان برو)
```nginx
server {
  server_name api.<دومينك>;
  location / { proxy_pass http://127.0.0.1:8090; proxy_set_header Host $host; proxy_set_header X-Forwarded-For $remote_addr; }
}
server {
  server_name live.<دومينك>;
  location / {
    proxy_pass http://127.0.0.1:7880;
    proxy_http_version 1.1;
    proxy_set_header Upgrade $http_upgrade;
    proxy_set_header Connection "upgrade";
    proxy_set_header Host $host;
    proxy_read_timeout 86400;
  }
}
```
بعد كده: `sudo nginx -t && sudo systemctl reload nginx && sudo certbot --nginx -d api.<دومينك> -d live.<دومينك>`

## ٥. النشر التلقائي من GitHub
في GitHub ← Settings ← Secrets and variables ← Actions:
- **Secrets**: `MURATTIL_SSH_HOST` (الـIP)، `MURATTIL_SSH_USER`، `MURATTIL_SSH_KEY` (مفتاح SSH خاص مخصوص للنشر)، و`MURATTIL_SSH_PORT` لو مش 22
- **Variables**: `MURATTIL_SERVER_URL` = `https://api.<دومينك>` (التطبيق بيتبني بيه)

أي تعديل في `server/` بيتجرّب وبعدين ينزل على السيرفر لوحده.

لوحة التحكم: `https://api.<دومينك>/admin`
