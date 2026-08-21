# RHEL Identity Troubleshooting Runbook

## 1. Classify the symptom

Determine whether the problem affects:

- Domain discovery or join
- Kerberos ticket acquisition
- User/group lookup
- Authentication
- Authorization
- Home-directory creation
- One host or many hosts

These are different stages and should not be treated as a single “AD problem.”

## 2. Validate host identity

```bash
hostnamectl
hostname -f
getent hosts "$(hostname -f)"
```

Confirm the intended FQDN and the relationship between hostname, DNS records, and computer account.

## 3. Validate DNS and service discovery

```bash
getent hosts dc01.lab.example
dig +short SRV _kerberos._tcp.lab.example
dig +short SRV _ldap._tcp.lab.example
dig -x 192.0.2.10
```

AD-aware DNS is foundational. Editing `/etc/hosts` can prove basic name mapping but does not replace SRV discovery.

## 4. Validate time

```bash
timedatectl
chronyc tracking
chronyc sources -v
```

Kerberos is time-sensitive. Correct the time source rather than repeatedly clearing caches or rejoining.

## 5. Validate network services

Check the documented AD flows between the client and the selected controllers. Typical services include DNS 53, Kerberos 88, LDAP 389, SMB 445, kpasswd 464, LDAPS 636 where used, and Global Catalog 3268/3269 where required. Validate both TCP and UDP where the protocol uses both.

## 6. Validate discovery and Kerberos

```bash
realm discover lab.example
adcli info lab.example
kinit testuser@LAB.EXAMPLE
klist
```

Use only synthetic lab principals in portfolio evidence.

## 7. Validate SSSD configuration and state

```bash
sudo stat -c '%U:%G %a %n' /etc/sssd/sssd.conf
sudo sssctl config-check
sudo sssctl domain-list
sudo sssctl domain-status lab.example
sudo systemctl status sssd --no-pager
sudo journalctl -u sssd --since '-30 minutes' --no-pager
```

Do not publish `sssd.conf`, keytabs, logs, or domain metadata without sanitization.

## 8. Separate lookup, authentication, and authorization

```bash
getent passwd 'testuser@lab.example'
id 'testuser@lab.example'
sudo sssctl user-checks 'testuser@lab.example'
```

- Lookup failure points toward NSS/SSSD/domain connectivity.
- Successful lookup plus failed password authentication points toward Kerberos, PAM, account state, or credentials.
- Successful identity and authentication plus denied login points toward access policy, HBAC-like controls, group membership, shell, or host restrictions.

## 9. Check caches only after dependencies

Cache removal is not a first diagnostic step. Preserve evidence, understand offline authentication impact, and follow the applicable change procedure before using destructive SSSD cache operations.

## 10. Rejoin only with evidence

Do not leave and rejoin the domain merely because authentication fails. A rejoin will not repair bad DNS, time, routing, firewall, PAM, NSS, or access policy—and can create duplicate or broken computer accounts.

## Validation

Confirm:

- Host FQDN and DNS records
- Time synchronization
- SRV discovery and required ports
- Realm membership
- SSSD configuration and service health
- Synthetic user and group lookup
- Kerberos ticket acquisition
- Intended login authorization
- Home-directory behavior
- Persistence after a planned reboot
