# Mautic Standalone Installation

Automated installation script for deploying Mautic as a standalone application on a clean server.

## Overview

This automation script installs and configures a complete Mautic environment with minimal manual intervention. It handles system preparation, service installation, database setup, and application deployment in a single execution.

## Components Installed

- **Nginx** - Web server
- **PHP-FPM** - PHP FastCGI Process Manager
- **MariaDB** - Database server
- **Mautic** - Marketing automation platform

## Target Environment

- **Operating System**: Huawei EulerOS (RHEL-compatible)
- **Package Manager**: dnf (with yum fallback)
- **Service Manager**: systemd


## Installation

### 1. Prepare the Script

Copy the script to the server:

```bash
vi /root/mautic-install.sh
```

Paste the script content and save.

Make the script executable:

```bash
chmod +x /root/mautic-install.sh
```

### 2. Execute the Script

Run as root:

```bash
bash /root/mautic-install.sh
```

Monitor installation progress:

```bash
tail -f /var/log/mautic-install.log
```

### 3. Access Mautic

Navigate to:

```
http://server_ip/s/login
```

Default credentials are defined in the script variables.

## Configuration

### Default Variables

The script uses the following default values (can be modified before execution):

```bash
MAUTIC_VERSION=5.0.3
WEB_ROOT=/var/www/html/mautic

DB_NAME=mautic
DB_USER=mautic
DB_PASS=Mautic@2026!Db#

ADMIN_USERNAME=admin
ADMIN_EMAIL=admin@example.com
ADMIN_PASSWORD=Admin@12345!
```

### SMTP Configuration

SMTP settings are stored in `/etc/mautic/smtp.env` and can be modified after installation.

Default placeholders:

```
SMTP_HOST=smtp.fake.local
SMTP_PORT=587
SMTP_USER=fake_user
SMTP_PASS=fake_password_123
SMTP_ENCRYPTION=tls
SMTP_FROM_EMAIL=fake@fake.local
SMTP_FROM_NAME=MyMautic
SMTP_AUTH_MODE=login
```

To apply SMTP changes:

```bash
/usr/local/bin/mautic-apply-smtp.sh
```

## Script Actions

### System Setup

1. Updates system packages
2. Installs Nginx, PHP-FPM, MariaDB, and required PHP extensions
3. Enables and starts all services
4. Configures PHP-FPM to use Unix socket
5. Sets proper permissions for PHP sessions

### Database Setup

1. Creates Mautic database with UTF8MB4 character set
2. Creates database user with secure password
3. Grants required privileges

### Mautic Deployment

1. Downloads Mautic release from GitHub
2. Extracts files to web root
3. Configures Nginx with security rules
4. Executes CLI-based installation (`mautic:install`)
5. Creates admin user automatically

### SMTP Configuration

1. Generates SMTP configuration file
2. Creates helper script for applying SMTP settings
3. Updates Mautic's `local.php` configuration

## Verification

### Check Services Status

```bash
systemctl status nginx
systemctl status php-fpm
systemctl status mariadb
```

### Verify Database

```bash
mysql -u mautic -p -e "SHOW DATABASES;"
```

### Check SMTP Configuration

```bash
ls -l /etc/mautic/smtp.env
cat /etc/mautic/smtp.env
```

### Review Logs

Installation log:

```bash
tail -f /var/log/mautic-install.log
```

SMTP application log:

```bash
tail -f /var/log/mautic-smtp-apply.log
```

## File Locations

| Component | Path |
|-----------|------|
| Web Root | `/var/www/html/mautic` |
| Nginx Config | `/etc/nginx/conf.d/mautic.conf` |
| PHP-FPM Config | `/etc/php-fpm.d/www.conf` |
| SMTP Config | `/etc/mautic/smtp.env` |
| SMTP Helper | `/usr/local/bin/mautic-apply-smtp.sh` |
| Installation Log | `/var/log/mautic-install.log` |
| SMTP Log | `/var/log/mautic-smtp-apply.log` |

## Security Notes

- Default passwords should be changed in production
- SMTP credentials file has restricted permissions (600)
- Nginx configuration includes security rules to block access to sensitive files
- PHP session directory has secure permissions

## Troubleshooting

### Services not running

Check service logs:

```bash
journalctl -u nginx -xe
journalctl -u php-fpm -xe
journalctl -u mariadb -xe
```

### Installation fails

Review installation log:

```bash
cat /var/log/mautic-install.log
```

### SMTP not working

Check SMTP configuration and logs:

```bash
cat /etc/mautic/smtp.env
tail -f /var/log/mautic-smtp-apply.log
```

