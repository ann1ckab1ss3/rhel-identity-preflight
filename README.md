# RHEL Identity Preflight

A read-only RHEL 8/9 readiness assessment and troubleshooting lab for Active Directory integration.

The project validates dependencies **before** a domain join or rejoin is attempted. It does not modify DNS, Kerberos, SSSD, PAM/NSS, host keys, or domain membership, and it never accepts or stores credentials.

## Skills demonstrated

- Active Directory integration from RHEL
- Forward, reverse, and SRV DNS validation
- Kerberos and LDAP dependency analysis
- Time-synchronization checks
- TCP service reachability
- `realmd`, `adcli`, SSSD, PAM, and NSS awareness
- User/group resolution and access validation
- Evidence-first troubleshooting and safe recovery

## Dependency model

```mermaid
flowchart TD
    J["RHEL domain integration"] --> H["Stable FQDN"]
    J --> D["AD-aware DNS"]
    J --> T["Synchronized time"]
    J --> N["Required network services"]
    J --> P["Packages and configuration"]
    D --> S["Kerberos and LDAP SRV records"]
    P --> I["Kerberos, SSSD, PAM, and NSS"]
```

## What the script checks

- Static hostname and fully qualified hostname
- Forward and reverse resolution
- DNS search/domain information
- AD Kerberos and LDAP SRV records when `dig` is installed
- Local time, NTP synchronization, and chrony sources
- TCP reachability to DNS, Kerberos, LDAP, SMB, kpasswd, LDAPS, and Global Catalog ports
- Required and recommended packages
- Existing realm, Kerberos, and SSSD configuration
- SSSD service state and recent logs
- Optional user lookup after an existing join

UDP reachability is not inferred from a successful TCP check. The report clearly labels TCP-only validation.

## Usage

```bash
chmod 0755 scripts/rhel-identity-preflight.sh

sudo scripts/rhel-identity-preflight.sh \
  --domain lab.example \
  --dc dc01.lab.example

sudo scripts/rhel-identity-preflight.sh \
  --domain lab.example \
  --dc dc01.lab.example \
  --user testuser@lab.example \
  --json
```

## Exit codes

| Code | Meaning |
|---:|---|
| `0` | Completed checks are healthy |
| `1` | Warning or recommended dependency missing |
| `2` | Critical readiness failure |
| `3` | One or more checks could not be completed |

## Safe join principle

Use an interactive prompt or approved credential mechanism. Never place a password in shell history, a script, a repository, process arguments, or screenshots.

```bash
sudo realm discover lab.example
sudo realm join lab.example --user authorized-join-account
```

The command above is documentation only; the preflight script does not run it.

## Repository structure

```text
rhel-identity-preflight/
├── README.md
├── LICENSE
├── SECURITY.md
├── scripts/rhel-identity-preflight.sh
├── docs/BUILD-GUIDE.md
├── docs/FAILURE-LABS.md
├── docs/TROUBLESHOOTING-RUNBOOK.md
├── configs/sssd.conf.example
└── samples/sample-output.txt
```

## Portfolio context

Part of [Annick Abisse's Linux Master Portfolio](https://github.com/ann1ckab1ss3). This lab uses synthetic identities, documentation domains, and isolated systems. It contains no employer domain names, users, credentials, or configuration.

## License

MIT License.
