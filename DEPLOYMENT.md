# Deployment Guide

CI/CD pipeline: GitHub Actions runs tests on every PR, then deploys to EC2 automatically when a PR is **merged into main**.

---

## Architecture

```
Developer → PR → GitHub Actions (tests) → Merge → GitHub Actions (deploy via SSH) → EC2
```

- **Port 5001** — Flask app (internal only)
- **Port 80** — Nginx reverse proxy (public)
- **App directory** — `/opt/wifi-qr-generator`
- **Service name** — `wifi-qr-generator` (systemd)

---

## Step 1 — Create GitHub Repository

1. Go to github.com → **New repository**
2. Name it `WIFI-QR-Code-Generator` (public or private)
3. Do **not** initialize with README (you already have code)
4. Push your local code:

```bash
git init
git add .
git commit -m "initial commit"
git branch -M main
git remote add origin https://github.com/YOUR_USERNAME/WIFI-QR-Code-Generator.git
git push -u origin main
```

---

## Step 2 — Launch EC2 Instance

1. Go to **AWS Console → EC2 → Launch Instance**
2. Choose **Ubuntu Server 22.04 LTS**
3. Instance type: `t2.micro` (free tier) or larger
4. **Key pair**: create a new one or use existing — download the `.pem` file
5. **Security Group** — open these ports:
   - SSH (22) — your IP only (or 0.0.0.0/0 for simplicity)
   - HTTP (80) — 0.0.0.0/0
6. Launch the instance and note the **Public IPv4 address**

---

## Step 3 — Initial EC2 Setup (run once)

SSH into your instance:
```bash
ssh -i your-key.pem ubuntu@YOUR_EC2_PUBLIC_IP
```

Edit `deploy.sh` to set your GitHub username and repo name, then run it:
```bash
# On your EC2 instance:
wget https://raw.githubusercontent.com/YOUR_USERNAME/WIFI-QR-Code-Generator/main/deploy.sh
nano deploy.sh   # set GITHUB_USERNAME and GITHUB_REPO at the top
chmod +x deploy.sh
./deploy.sh
```

This installs Python, Nginx, clones the repo, creates the systemd service, and starts everything.

---

## Step 4 — Add GitHub Secrets

Go to your GitHub repo → **Settings → Secrets and variables → Actions → New repository secret**

Add these three secrets:

| Secret name | Value |
|---|---|
| `EC2_HOST` | Your EC2 public IPv4 (e.g. `54.123.45.67`) |
| `EC2_USER` | `ubuntu` |
| `EC2_SSH_KEY` | Full contents of your `.pem` file |

To get your key contents:
```bash
cat your-key.pem
# Copy everything including -----BEGIN RSA PRIVATE KEY----- and -----END-----
```

---

## Step 5 — Enable Branch Protection (recommended)

This forces all changes through PRs so the CI/CD trigger works correctly:

1. GitHub repo → **Settings → Branches → Add branch protection rule**
2. Branch name pattern: `main`
3. Check **Require a pull request before merging**
4. Check **Require status checks to pass** → select `Run Tests`
5. Save

---

## How the Pipeline Works

```
PR opened/updated  →  tests run (pytest)
PR merged to main  →  tests run → deploy to EC2
```

The deploy job:
1. SSHs into EC2
2. `git reset --hard origin/main` (pulls latest)
3. Updates pip dependencies
4. Restarts `wifi-qr-generator` service
5. Reloads nginx
6. Verifies service is active (fails the job if not)

---

## Monitoring

```bash
# App logs
sudo journalctl -u wifi-qr-generator -f

# Service status
sudo systemctl status wifi-qr-generator

# Nginx status
sudo systemctl status nginx

# Manual restart
sudo systemctl restart wifi-qr-generator
```

---

## Troubleshooting

**SSH connection fails in GitHub Actions**
- Verify `EC2_HOST` has no trailing spaces
- Make sure port 22 is open in your EC2 security group
- Confirm the key in `EC2_SSH_KEY` matches the key pair used when launching the instance

**Service fails to start after deploy**
- SSH in and run: `sudo journalctl -u wifi-qr-generator -n 50`
- Check for Python import errors or missing dependencies

**Permission denied on systemctl**
- The `deploy.sh` adds a sudoers rule for `systemctl restart/reload` without password
- If running manually: `sudo systemctl restart wifi-qr-generator`
