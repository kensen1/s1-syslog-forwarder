# SentinelOne Syslog-ng Multi-Source Setup

Author: Ken Sampson (ken@sentinelone.com)

This project bundles three deployment paths for turning a Linux host into a
centralized syslog collector that forwards logs to the **SentinelOne HTTP
Event Collector**, with per-source-group API keys and sourcetypes.

## Contents

| File | Target OS | Approach |
| --- | --- | --- |
| `sentinelone_syslog_ng_multi_source_setup.sh` | Fedora / RHEL / AlmaLinux / Rocky / CentOS Stream (DNF) | Interactive CLI prompts |
| `sentinelone_syslog_ng_multi_source_setup_ubuntu.sh` | Ubuntu 24.10+ | Interactive CLI prompts (APT + UFW) |
| `setup_ui.sh` | Fedora / RHEL / CentOS Stream | Installs packages, configures firewall, then launches a local web UI (`sentinelone_configurator.html`) that generates the config for you |

All three produce a syslog-ng config at:

```
/etc/syslog-ng/conf.d/sentinelone_multi_source.conf
```

## What the generated config does

- Listens on **UDP/514** for all incoming syslog messages (`flags(no-parse)`).
- For each source group, adds a `netmask()`-based filter on source IPs/CIDRs.
- Ships matching messages via `http()` to
  `https://ingest.<region>.sentinelone.net/services/collector/raw?sourcetype=<sourcetype>`
  with `Authorization: Bearer <api_key>`, gzip compression, and batching
  (`batch-lines(5000)`, `batch-bytes(6000k)`, `batch-timeout(10000)`, `workers(4)`).
- Uses `flags(final)` on each log path so a message is routed to exactly one destination.

## Prerequisites

- `sudo`/root on the collector host.
- Outbound HTTPS (TCP/443) to the SentinelOne ingest endpoint.
- Inbound UDP/514 allowed from your log sources.
- For each source group you need:
  - IPs or CIDR ranges of the sending devices
  - A SentinelOne API key
  - A SentinelOne sourcetype (parser) name

## Option 1 — DNF (Fedora/RHEL/Rocky/Alma)

```bash
chmod +x sentinelone_syslog_ng_multi_source_setup.sh
sudo ./sentinelone_syslog_ng_multi_source_setup.sh
```

Prompts walk through each source group, then offer to restart `syslog-ng`.

## Option 2 — Ubuntu (24.10+)

Ubuntu 24.10 ships a syslog-ng new enough to have the `http()` destination
bundled (no separate `syslog-ng-http` package).

```bash
chmod +x sentinelone_syslog_ng_multi_source_setup_ubuntu.sh
sudo ./sentinelone_syslog_ng_multi_source_setup_ubuntu.sh
```

Uses `ufw` for the firewall rule (UDP/514).

## Option 3 — Web UI (recommended for complex setups)

`setup_ui.sh` installs required packages, opens UDP/514 and TCP/8080 in
firewalld, writes `sentinelone_configurator.html`, and launches
`python3 -m http.server 8080` in the current directory.

```bash
chmod +x setup_ui.sh
sudo ./setup_ui.sh
```

Then from a browser on your workstation:

```
http://<collector_ip>:8080/sentinelone_configurator.html
```

The web UI lets you:

- Pick the ingest region (US1/EU1/APAC or custom URL) and listen port.
- Add/remove any number of source groups with name, IPs/CIDRs, API key, sourcetype.
- Generate and copy:
  - **A.** `sudo nano /etc/syslog-ng/conf.d/sentinelone_multi_source.conf`
  - **B.** the full syslog-ng config block
  - **C.** `sudo syslog-ng --syntax-only && sudo systemctl restart syslog-ng && sudo systemctl status syslog-ng --no-pager`

Clipboard copy works even over plain HTTP (uses an `execCommand('copy')`
fallback when the Clipboard API is unavailable).

Press **Ctrl+C** in the SSH session running `setup_ui.sh` to stop the web
server once you're done. Closing the firewall hole afterwards is recommended:

```bash
sudo firewall-cmd --remove-port=8080/tcp --permanent && sudo firewall-cmd --reload
```

## Verification

```bash
sudo systemctl status syslog-ng
sudo journalctl -u syslog-ng -e -f

# Incoming syslog from a source device:
sudo tcpdump -i <iface> -A udp port 514 and host <source_ip>

# Outgoing to SentinelOne:
sudo tcpdump -i <iface> -A tcp port 443 and host ingest.us1.sentinelone.net
```

## Security notes

- API keys are written in plaintext into `/etc/syslog-ng/conf.d/sentinelone_multi_source.conf`.
  Restrict permissions: `sudo chmod 600 /etc/syslog-ng/conf.d/sentinelone_multi_source.conf`.
- The web UI is served over **HTTP** on port 8080 and has no authentication.
  Only run it on trusted networks and shut it down (`Ctrl+C`) as soon as you've
  applied the config. Remove the 8080/tcp firewall rule afterwards.
- Sourcetypes must match the parser name configured in your SentinelOne tenant.
