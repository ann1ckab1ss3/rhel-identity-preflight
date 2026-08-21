# RHEL and Active Directory Lab Build Guide

## Lab topology

| Node | Role | Example address |
|---|---|---|
| `dc01.lab.example` | Windows Server AD DS and DNS | `192.0.2.10` |
| `rhel01.lab.example` | RHEL 8/9 domain member | `192.0.2.20` |

Replace documentation addresses with an isolated lab network.

## 1. Prepare Active Directory

On the Windows Server lab system:

- Install AD DS and DNS.
- Create the `lab.example` forest.
- Verify the DC registers Kerberos and LDAP SRV records.
- Create a delegated lab account permitted to join computers.
- Create a synthetic test user and group.
- Configure time correctly for the domain hierarchy.

Do not use a Domain Administrator account for routine joins.

## 2. Configure RHEL identity prerequisites

Set a stable FQDN:

```bash
sudo hostnamectl set-hostname rhel01.lab.example
hostnamectl
hostname -f
```

Configure the RHEL client to use the AD DNS server through NetworkManager. Replace the connection name and address values:

```bash
nmcli connection show
sudo nmcli connection modify '<connection>' ipv4.dns '192.0.2.10' ipv4.dns-search 'lab.example'
sudo nmcli connection up '<connection>'
```

Install integration packages:

```bash
sudo dnf install -y realmd sssd adcli krb5-workstation oddjob oddjob-mkhomedir samba-common-tools bind-utils
```

Confirm time synchronization:

```bash
timedatectl
chronyc tracking
chronyc sources -v
```

## 3. Run preflight

```bash
sudo scripts/rhel-identity-preflight.sh --domain lab.example --dc dc01.lab.example
```

Resolve critical failures before attempting enrollment. Treat unknown checks as incomplete evidence rather than success.

## 4. Discover and join interactively

```bash
sudo realm discover lab.example
sudo realm join lab.example --user authorized-join-account
```

Enter the password only at the interactive prompt. Do not use `echo`, command-line passwords, environment variables, shell scripts, or repository files for join credentials.

## 5. Validate enrollment

```bash
realm list
systemctl is-active sssd
sssctl config-check
sssctl domain-list
getent passwd 'testuser@lab.example'
id 'testuser@lab.example'
sudo journalctl -u sssd --since '-30 minutes' --no-pager
```

If home-directory creation is required:

```bash
sudo authselect current
sudo authselect enable-feature with-mkhomedir
sudo systemctl enable --now oddjobd
```

Confirm the chosen access policy before allowing interactive logins.

## 6. Test Kerberos

As the synthetic user:

```bash
kinit testuser@LAB.EXAMPLE
klist
kdestroy
```

Never capture tickets, caches, keytabs, passwords, or real usernames in portfolio screenshots.

## 7. Capture sanitized evidence

```bash
sudo scripts/rhel-identity-preflight.sh \
  --domain lab.example \
  --dc dc01.lab.example \
  --user testuser@lab.example | tee identity-preflight-evidence.txt
```

Review the output before publishing it.
