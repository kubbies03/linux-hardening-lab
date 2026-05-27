# Linux Hardening Lab

Automated Linux security baseline using Ansible — SSH hardening, UFW firewall, Fail2ban brute-force protection, auditd logging, and kernel hardening. Validates compliance against CIS Ubuntu 22.04 Benchmark.

**Achieved: 93% CIS compliance (30/32 controls) on Ubuntu Server 22.04+ per CIS Ubuntu 22.04 Benchmark.**

---

## What it does

| Role | What gets hardened |
|------|--------------------|
| `ssh-hardening` | Custom port, no root login, no password auth, strong ciphers, idle timeout, login banner |
| `ufw` | Default deny inbound, rate-limit SSH, whitelist Node Exporter |
| `fail2ban` | SSH jail — ban after 5 failures, 1 hour ban, syslog output |
| `auditd` | Track sudo, identity changes, file deletions, kernel modules, network config |
| `kernel-hardening` | Disable IP forwarding, redirects, source routing — enable SYN cookies, ASLR |

---

## Requirements

- Ubuntu Server 22.04+ (target host)
- Ansible installed on control/target node
- SSH key-based access to target

---

## Quickstart

### 1. Install Ansible on target server

```bash
sudo apt update && sudo apt install -y ansible-core
```

### 2. Clone repo

```bash
git clone https://github.com/kubbies03/linux-hardening-lab.git ~/linux-hardening
cd ~/linux-hardening
```

### 3. Setup SSH key (self-apply mode)

```bash
ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519 -N ""
cat ~/.ssh/id_ed25519.pub >> ~/.ssh/authorized_keys
chmod 600 ~/.ssh/authorized_keys
ssh-keyscan -H localhost >> ~/.ssh/known_hosts
```

### 4. Configure inventory

Edit [ansible/inventory/hosts.yml](ansible/inventory/hosts.yml):

```yaml
all:
  children:
    linux:
      hosts:
        my-server:
          ansible_host: localhost
          ansible_port: 22           # change to 2222 after first run
          ansible_user: <your-user>
          ansible_ssh_private_key_file: ~/.ssh/id_ed25519
          ansible_python_interpreter: /usr/bin/python3
```

### 5. Run hardening

```bash
cd ~/linux-hardening/ansible

# Test connection first
ansible linux -m ping

# Dry run
ansible-playbook site.yml --check

# Apply all roles
ansible-playbook site.yml

# Apply individual roles
ansible-playbook site.yml --tags ssh
ansible-playbook site.yml --tags firewall
ansible-playbook site.yml --tags fail2ban
ansible-playbook site.yml --tags audit
ansible-playbook site.yml --tags kernel
```

> **Note:** After `--tags ssh` runs, SSH moves to port 2222. Update `ansible_port: 2222` in inventory before running again.

### 6. Check compliance

```bash
sudo bash ~/linux-hardening/scripts/cis-check.sh
```

---

## CIS Benchmark Results

```
Results: 30 PASS | 0 FAIL | 2 WARN
Compliance Score: 93% (30/32 controls)
```

| Category | Controls | Result |
|----------|---------|--------|
| SSH Configuration | 6 | 6/6 PASS |
| Firewall (UFW) | 2 | 2/2 PASS |
| Fail2ban | 2 | 2/2 PASS |
| Audit Logging | 4 | 4/4 PASS |
| Users & Auth | 4 | 2/4 PASS, 2 WARN |
| File Permissions | 4 | 4/4 PASS |
| Kernel Parameters | 5 | 5/5 PASS |
| Unnecessary Services | 5 | 5/5 PASS |

---

## Configuration

All variables in [ansible/group_vars/all.yml](ansible/group_vars/all.yml):

| Variable | Default | Description |
|----------|---------|-------------|
| `ssh_port` | `2222` | SSH port (changed from 22) |
| `ssh_allowed_users` | `{{ ansible_user }}` | Users allowed to SSH |
| `ssh_idle_timeout` | `300` | Session idle timeout (seconds) |
| `ssh_max_auth_tries` | `3` | Max failed auth attempts |
| `fail2ban_ssh_maxretry` | `5` | Failures before ban |
| `fail2ban_ssh_bantime` | `3600` | Ban duration (seconds) |
| `fail2ban_whitelist_ips` | `[127.0.0.1]` | IPs never banned |

---

## Scripts

| Script | Usage |
|--------|-------|
| `scripts/cis-check.sh` | Run CIS compliance check, output PASS/FAIL/WARN per control |
| `scripts/hardening-report.sh` | Generate JSON compliance report |
| `scripts/push-metrics.sh` | Push CIS score to Prometheus Pushgateway |

---

## Demo Workflow

```bash
# 1. Apply full hardening baseline
ansible-playbook site.yml
# → 93% CIS compliance

# 2. Simulate brute-force SSH attack (from another terminal)
for i in {1..6}; do ssh -p 2222 root@localhost; done
# → Fail2ban bans the IP after 5 attempts

# 3. Check banned IPs
sudo fail2ban-client status sshd

# 4. View audit trail — who used sudo and when
sudo ausearch -k sudo_usage | aureport -i

# 5. Unban IP
sudo fail2ban-client set sshd unbanip <IP>
```

---

## Troubleshooting

```bash
# Test Ansible connection
ansible linux -m ping

# Check SSH config
sudo sshd -T | grep -E "(port|permitroot|passwordauth|allowusers)"

# Check UFW rules
sudo ufw status verbose

# Check Fail2ban jails
sudo fail2ban-client status

# Check auditd rules
sudo auditctl -l

# View sshd logs
sudo journalctl -u sshd -n 50
```
