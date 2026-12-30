#!/bin/bash
# update-apache-php.sh, by Gemini (Google 2026-12-29)

# Save this as update-apache-php.sh, make it executable (chmod +x update-apache-php.sh), and run it with sudo.

# Ensure the script is run as root
if [[ $EUID -ne 0 ]]; then
   echo "Error: This script must be run as root (use sudo)." 
   exit 1
fi

# 1. Detect the current default CLI PHP version (e.g., 8.3, 8.4)
PHP_VER=$(php -r 'echo PHP_MAJOR_VERSION.".".PHP_MINOR_VERSION;' 2>/dev/null)

if [ -z "$PHP_VER" ]; then
    echo "Error: Could not detect an installed PHP version."
    exit 1
fi

echo "Detected current PHP version: $PHP_VER"

# 2. Verify that libapache2-mod-php is installed for this version
if [ ! -e "/etc/apache2/mods-available/php${PHP_VER}.load" ]; then
    echo "Error: Apache module php${PHP_VER} is not installed."
    echo "Install it first using: apt update && apt install libapache2-mod-php${PHP_VER}"
    exit 1
fi

# 3. Backup and update hardcoded PHP paths/versions in VirtualHosts
BACKUP_DIR="/etc/apache2/sites-available/backup_$(date +%Y%m%d_%H%M%S)"
mkdir -p "$BACKUP_DIR"
cp /etc/apache2/sites-available/*.conf "$BACKUP_DIR/" 2>/dev/null
echo "Backed up VirtualHost configs to $BACKUP_DIR"

echo "Updating hardcoded PHP versions and socket paths in VirtualHosts..."
for site in /etc/apache2/sites-available/*.conf; do
    if [ -e "$site" ]; then
        # Updates /run/php/phpX.X-fpm.sock paths if any exist
        sed -i -E "s|/run/php/php[0-9]+\.[0-9]+-fpm\.sock|/run/php/php${PHP_VER}-fpm.sock|g" "$site"
        # Updates any hardcoded phpX.X module or directory references
        sed -i -E "s|php[0-9]+\.[0-9]+|php${PHP_VER}|g" "$site"
    fi
done

# 4. Disable all older PHP modules and any lingering FPM configs
echo "Disabling older PHP versions in Apache..."
for mod in /etc/apache2/mods-enabled/php*.load; do
    if [ -e "$mod" ]; then
        MOD_NAME=$(basename "$mod" .load)
        a2dismod "$MOD_NAME" >/dev/null
    fi
done

for conf in /etc/apache2/conf-enabled/php*-fpm.conf; do
    if [ -e "$conf" ]; then
        CONF_NAME=$(basename "$conf" .conf)
        a2disconf "$CONF_NAME" >/dev/null
    fi
done

# 5. Enable the current mod_php version
echo "Enabling mod_php ${PHP_VER}..."
a2enmod "php${PHP_VER}" >/dev/null

# 6. Test configuration and reload Apache
echo "Testing Apache configuration..."
if apache2ctl configtest; then
    echo "Reloading Apache..."
    systemctl reload apache2
    echo "Success! Apache is now running mod_php $PHP_VER."
else
    echo "Error: Apache configuration test failed. You can restore backups from $BACKUP_DIR."
    exit 1
fi