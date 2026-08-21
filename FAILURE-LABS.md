# Controlled Failure Labs

Use disposable systems with console access. Introduce one failure at a time, capture evidence, explain the failure domain, and roll back before continuing.

## Lab 1: Short hostname instead of an FQDN

Set the RHEL hostname to `rhel01`, run preflight, and compare `hostnamectl` with `hostname -f`.

Rollback:

```bash
sudo hostnamectl set-hostname rhel01.lab.example
```

## Lab 2: Client uses non-AD DNS

Temporarily configure the lab client to use a resolver that does not host `lab.example`.

Expected evidence: public resolution might work, while DC host and AD SRV queries fail.

Rollback from the console by restoring the AD DNS server in the NetworkManager connection.

## Lab 3: Reverse lookup missing

Remove the synthetic RHEL or DC PTR record from the lab reverse zone.

Expected evidence: forward resolution succeeds but reverse validation warns. Document when reverse DNS is required by the environment and tooling.

## Lab 4: Clock skew

Disable time synchronization only on a disposable client and set the clock more than five minutes away from the DC.

Expected evidence: Kerberos authentication fails even when DNS and ports work.

Rollback:

```bash
sudo timedatectl set-ntp true
chronyc tracking
```

## Lab 5: Kerberos port blocked

Use the client firewall or isolated lab network controls to block the DC's TCP/88 temporarily.

Expected evidence: DNS succeeds, but the preflight Kerberos TCP check fails.

Rollback immediately after collecting evidence. Validate UDP/88 separately because the script's port test is TCP-only.

## Lab 6: Insecure SSSD configuration permissions

On a disposable already-joined client:

```bash
sudo chmod 0644 /etc/sssd/sssd.conf
sudo systemctl restart sssd
```

Expected evidence: the preflight flags the mode, and SSSD may refuse the configuration.

Rollback:

```bash
sudo chown root:root /etc/sssd/sssd.conf
sudo chmod 0600 /etc/sssd/sssd.conf
sudo restorecon -v /etc/sssd/sssd.conf
sudo systemctl restart sssd
```

## Lab 7: Access policy blocks a valid user

Keep identity lookup working, then use a restrictive realm/SSSD access policy for a synthetic user.

Expected evidence: `getent` and `id` resolve the user, but login authorization fails. This separates identity resolution from access control.
