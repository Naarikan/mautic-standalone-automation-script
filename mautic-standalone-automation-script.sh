#!/usr/bin/env bash
set -euo pipefail
exec > /var/log/mautic-install.log 2>&1

MAUTIC_VERSION="${MAUTIC_VERSION:-5.0.3}"
WEB_ROOT="${WEB_ROOT:-/var/www/html/mautic}"

URL1="https://github.com/mautic/mautic/releases/download/${MAUTIC_VERSION}/${MAUTIC_VERSION}.zip"
URL2="https://github.com/mautic/mautic/releases/download/${MAUTIC_VERSION}/mautic-${MAUTIC_VERSION}.zip"

DB_NAME="${DB_NAME:-mautic}"
DB_USER="${DB_USER:-mautic}"
DB_PASS="${DB_PASS:-Mautic@2026!Db#}"

ADMIN_FIRSTNAME="${ADMIN_FIRSTNAME:-Admin}"
ADMIN_LASTNAME="${ADMIN_LASTNAME:-User}"
ADMIN_USERNAME="${ADMIN_USERNAME:-admin}"
ADMIN_EMAIL="${ADMIN_EMAIL:-admin@example.com}"
ADMIN_PASSWORD="${ADMIN_PASSWORD:-Admin@12345!}"

SERVER_IP="$(hostname -I 2>/dev/null | awk '{print $1}' || true)"
SITE_URL="${SITE_URL:-http://${SERVER_IP:-127.0.0.1}}"

SMTP_HOST="${SMTP_HOST:-smtp.fake.local}"
SMTP_PORT="${SMTP_PORT:-587}"
SMTP_USER="${SMTP_USER:-fake_user}"
SMTP_PASS="${SMTP_PASS:-fake_password_123}"
SMTP_ENCRYPTION="${SMTP_ENCRYPTION:-tls}"
SMTP_FROM_EMAIL="${SMTP_FROM_EMAIL:-fake@fake.local}"
SMTP_FROM_NAME="${SMTP_FROM_NAME:-MyMautic}"
SMTP_AUTH_MODE="${SMTP_AUTH_MODE:-login}"

PM="dnf"
command -v dnf >/dev/null 2>&1 || PM="yum"

$PM -y update || true
$PM -y install nginx mariadb-server wget unzip \
  php php-fpm php-mysqlnd php-intl php-mbstring php-curl php-gd php-xml php-opcache php-cli || true

systemctl enable --now nginx php-fpm mariadb

cat > /etc/php.d/99-mautic.ini <<'EOF'
memory_limit = 512M
max_execution_time = 300
date.timezone = Europe/Istanbul
EOF

FPM="/etc/php-fpm.d/www.conf"
sed -i 's/^user = .*/user = nginx/' "$FPM"
sed -i 's/^group = .*/group = nginx/' "$FPM"
sed -i 's|^listen = .*|listen = /run/php-fpm/www.sock|' "$FPM"

grep -q '^listen.owner' "$FPM" && sed -i 's/^listen.owner.*/listen.owner = nginx/' "$FPM" || echo 'listen.owner = nginx' >> "$FPM"
grep -q '^listen.group' "$FPM" && sed -i 's/^listen.group.*/listen.group = nginx/' "$FPM" || echo 'listen.group = nginx' >> "$FPM"
grep -q '^listen.mode'  "$FPM" && sed -i 's/^listen.mode.*/listen.mode = 0660/'  "$FPM" || echo 'listen.mode = 0660'  >> "$FPM"

sed -i 's/^listen\.acl_users/;listen.acl_users/' "$FPM" 2>/dev/null || true
sed -i 's/^listen\.acl_groups/;listen.acl_groups/' "$FPM" 2>/dev/null || true

mkdir -p /run/php-fpm
chown nginx:nginx /run/php-fpm || true
systemctl restart php-fpm

mkdir -p /var/lib/php/session
chown nginx:nginx /var/lib/php/session
chmod 1733 /var/lib/php/session

mysql -u root <<SQL
CREATE DATABASE IF NOT EXISTS ${DB_NAME} CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
CREATE USER IF NOT EXISTS '${DB_USER}'@'localhost' IDENTIFIED BY '${DB_PASS}';
GRANT ALL PRIVILEGES ON ${DB_NAME}.* TO '${DB_USER}'@'localhost';
FLUSH PRIVILEGES;
SQL

mkdir -p "$WEB_ROOT"
cd /tmp
wget -q -O mautic.zip "$URL1" || wget -q -O mautic.zip "$URL2"

rm -rf "${WEB_ROOT:?}/"*
unzip -q mautic.zip -d "$WEB_ROOT"
chown -R nginx:nginx /var/www/html

DOCROOT="$WEB_ROOT"
[[ -f "$WEB_ROOT/public/index.php" ]] && DOCROOT="$WEB_ROOT/public"

if [[ -d /etc/nginx/default.d ]]; then
  for f in /etc/nginx/default.d/*.conf; do [ -e "$f" ] && mv "$f" "$f.bak"; done
fi

cat > /etc/nginx/conf.d/mautic.conf <<EOFNGINX
server {
  listen 80 default_server;
  server_name _;
  root ${DOCROOT};
  index index.php;

  location / {
    try_files \$uri /index.php?\$query_string;
  }

  location ~* ^/(app|bin|var|vendor|translations)/.*\.(php|ini|log|sh|sql|yml|yaml|twig|json|lock)$ {
    deny all;
  }

  location ~ /\. {
    deny all;
  }

  location ~ \.php$ {
    include fastcgi_params;
    fastcgi_pass unix:/run/php-fpm/www.sock;
    fastcgi_param SCRIPT_FILENAME \$document_root\$fastcgi_script_name;
  }
}
EOFNGINX

if ! nginx -t 2>/dev/null; then
  [[ -f /etc/nginx/fastcgi.conf ]] && sed -i 's/include fastcgi_params;/include fastcgi.conf;/' /etc/nginx/conf.d/mautic.conf
fi

nginx -t
systemctl reload nginx

umask 077
mkdir -p /etc/mautic
cat > /etc/mautic/smtp.env <<EOFSMTP
SMTP_HOST=${SMTP_HOST}
SMTP_PORT=${SMTP_PORT}
SMTP_USER=${SMTP_USER}
SMTP_PASS=${SMTP_PASS}
SMTP_ENCRYPTION=${SMTP_ENCRYPTION}
SMTP_FROM_EMAIL=${SMTP_FROM_EMAIL}
SMTP_FROM_NAME=${SMTP_FROM_NAME}
SMTP_AUTH_MODE=${SMTP_AUTH_MODE}
WEB_ROOT=${WEB_ROOT}
EOFSMTP
chmod 600 /etc/mautic/smtp.env

cat > /usr/local/bin/mautic-apply-smtp.sh <<'EOFHELPER'
#!/usr/bin/env bash
set -euo pipefail
exec >> /var/log/mautic-smtp-apply.log 2>&1

source /etc/mautic/smtp.env

LOCAL=""
for f in "${WEB_ROOT}/config/local.php" "${WEB_ROOT}/app/config/local.php"; do
  [[ -f "$f" ]] && LOCAL="$f" && break
done

if [[ -z "$LOCAL" ]]; then
  echo "[ERROR] local.php not found."
  exit 1
fi

LOCAL="$LOCAL" \
SMTP_HOST="$SMTP_HOST" \
SMTP_PORT="$SMTP_PORT" \
SMTP_USER="$SMTP_USER" \
SMTP_PASS="$SMTP_PASS" \
SMTP_ENCRYPTION="$SMTP_ENCRYPTION" \
SMTP_AUTH_MODE="$SMTP_AUTH_MODE" \
SMTP_FROM_NAME="$SMTP_FROM_NAME" \
SMTP_FROM_EMAIL="$SMTP_FROM_EMAIL" \
php -r '
$local=getenv("LOCAL");
$parameters = null;
include $local;

if (!isset($parameters) || !is_array($parameters)) {
  fwrite(STDERR,"local.php did not define \$parameters as array\n");
  exit(1);
}

$parameters["mailer_transport"]="smtp";
$parameters["mailer_host"]=getenv("SMTP_HOST");
$parameters["mailer_port"]=(string)(int)getenv("SMTP_PORT");
$parameters["mailer_user"]=getenv("SMTP_USER");
$parameters["mailer_password"]=getenv("SMTP_PASS");

$enc=getenv("SMTP_ENCRYPTION");
$parameters["mailer_encryption"]=($enc==="" ? null : $enc);

$parameters["mailer_auth_mode"]=getenv("SMTP_AUTH_MODE") ?: "login";
$parameters["mailer_from_name"]=getenv("SMTP_FROM_NAME");
$parameters["mailer_from_email"]=getenv("SMTP_FROM_EMAIL");

$out = "<?php\n\$parameters = ".var_export($parameters,true).";\n";
file_put_contents($local, $out);
echo "[OK] SMTP written to $local\n";
'
EOFHELPER
chmod +x /usr/local/bin/mautic-apply-smtp.sh

cd "$WEB_ROOT"
runuser -u nginx -- php bin/console mautic:install "$SITE_URL" \
  --force \
  --db_driver=pdo_mysql \
  --db_host=127.0.0.1 \
  --db_port=3306 \
  --db_name="$DB_NAME" \
  --db_user="$DB_USER" \
  --db_password="$DB_PASS" \
  --admin_firstname="$ADMIN_FIRSTNAME" \
  --admin_lastname="$ADMIN_LASTNAME" \
  --admin_username="$ADMIN_USERNAME" \
  --admin_email="$ADMIN_EMAIL" \
  --admin_password="$ADMIN_PASSWORD" \
  --no-interaction

/usr/local/bin/mautic-apply-smtp.sh
chown -R nginx:nginx "$WEB_ROOT"

echo "INSTALL_DONE"
echo "URL: ${SITE_URL}/s/login"
echo "ADMIN_USERNAME: ${ADMIN_USERNAME}"
echo "ADMIN_PASSWORD: ${ADMIN_PASSWORD}"
echo "Logs: /var/log/mautic-install.log | /var/log/mautic-smtp-apply.log"
