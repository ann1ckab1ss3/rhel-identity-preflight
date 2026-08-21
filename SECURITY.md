# Security Policy

- The preflight script is read-only and never joins or leaves a domain.
- It never accepts, stores, logs, or transmits credentials.
- Never place passwords in command arguments, environment variables, scripts, screenshots, or repositories.
- Do not publish production domain names, controllers, users, groups, computer accounts, SSSD configuration, Kerberos configuration, keytabs, tickets, caches, or logs.
- Use a delegated join account rather than a Domain Administrator account.
- Treat DNS, time, network, and access-policy changes as controlled infrastructure changes.
- Do not clear SSSD caches or rejoin a host without preserving evidence and understanding operational impact.
