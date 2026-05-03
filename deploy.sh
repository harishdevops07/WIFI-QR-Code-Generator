#!/bin/bash
# Initial EC2 setup script — run this ONCE on a fresh Ubuntu EC2 instance.
# After this, all future deployments happen automatically via GitHub Actions.

set -e

# ─── CONFIGURE THESE BEFORE RUNNING ────────────────────────────────────────
GITHUB_USERNAME="YOUR_GITHUB_USERNAME"          # e.g. johndoe
GITHUB_REPO="WIFI-QR-Code-Generator"           # your GitHub repo name
# ────────────────────────────────────────────────────────────────────────────

REPO_URL="https://github.com/${GITHUB_USERNAME}/${GITHUB_REPO}.git"
APP_DIR="/opt/wifi-qr-generator"

echo "Starting initial deployment of WiFi QR Generator..."

# Update system packages
sudo apt update
sudo apt upgrade -y

# Install required packages
sudo apt install -y python3 python3-pip python3-venv nginx git

# Create application directory
sudo mkdir -p "$APP_DIR"
sudo chown "$USER":"$USER" "$APP_DIR"

# Clone or update repository
if [ -d "${APP_DIR}/.git" ]; then
    echo "Repository already exists, pulling latest changes..."
    cd "$APP_DIR"
    git pull origin main
else
    echo "Cloning repository from ${REPO_URL}..."
    git clone "$REPO_URL" "$APP_DIR"
    cd "$APP_DIR"
fi

# Create virtual environment and install dependencies
python3 -m venv venv
source venv/bin/activate
pip install --upgrade pip
pip install -r requirements.txt

# Configure nginx
sudo cp nginx.conf /etc/nginx/sites-available/wifi-qr-generator
sudo ln -sf /etc/nginx/sites-available/wifi-qr-generator /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t

# Create systemd service
sudo tee /etc/systemd/system/wifi-qr-generator.service > /dev/null << EOF
[Unit]
Description=WiFi QR Code Generator Flask App
After=network.target

[Service]
Type=simple
User=${USER}
WorkingDirectory=${APP_DIR}
Environment=PATH=${APP_DIR}/venv/bin
ExecStart=${APP_DIR}/venv/bin/python app.py
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

# Grant the app user passwordless sudo for service management (required by CI/CD)
echo "${USER} ALL=(ALL) NOPASSWD: /bin/systemctl restart wifi-qr-generator, /bin/systemctl reload nginx, /bin/systemctl is-active wifi-qr-generator" \
  | sudo tee /etc/sudoers.d/wifi-qr-generator > /dev/null

# Start services
sudo systemctl daemon-reload
sudo systemctl enable wifi-qr-generator
sudo systemctl start wifi-qr-generator
sudo systemctl enable nginx
sudo systemctl start nginx

echo ""
echo "Initial setup complete!"
echo "Application running at: http://$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4)"
echo ""
echo "To check logs:  sudo journalctl -u wifi-qr-generator -f"
echo "To check nginx: sudo systemctl status nginx"
