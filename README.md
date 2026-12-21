<div align="center">

<img src=".github/banner.svg" width="100%" alt="HideRoute" />

<br/>
<br/>

<p>
  <a href="LICENSE"><img src=".github/badges/license.svg" alt="All Rights Reserved" height="40" /></a>
  &nbsp;
  <img src=".github/badges/multiloc.svg" alt="Multi-Location" height="40" />
  &nbsp;
  <img src=".github/badges/socks5.svg" alt="SOCKS5 127.0.0.1" height="40" />
  &nbsp;
  <img src=".github/badges/ram.svg" alt="3MB RAM per Node" height="40" />
</p>
<p>
  <img src=".github/badges/netns.svg" alt="ip netns Isolated" height="40" />
  &nbsp;
  <img src=".github/badges/autoreconnect.svg" alt="Auto-Best & Heal" height="40" />
</p>

<br/>

**A bold, ultra-lightweight multi-location SOCKS5 gateway — built for any proxy panel or Linux server.**

*Isolated namespaces. ~3 MB RAM per node. Auto-best ping selection. Zero host route interference.*

</div>

<br/>

<img src=".github/sections/why.svg" width="380" alt="Why HideRoute" />

<table>
<tr>
<td width="50%" valign="top">

**Zero host impact**

Every location runs inside its own isolated **Linux Network Namespace (`ip netns`)**. Your VPS default route, SSH session, and existing services stay 100% untouched.

</td>
<td width="50%" valign="top">

**Insanely lightweight**

Powered by isolated **hide.me** tunnels and C-based **microsocks** — each active exit location consumes roughly **3–5 MB RAM** with near-zero CPU usage.

</td>
</tr>
<tr>
<td width="50%" valign="top">

**Auto-Best Connect**

Add your Hide.me accounts and press **`[3]`**. HideRoute benchmarks servers in parallel and connects the top locations with **0% packet loss and lowest ping**.

</td>
<td width="50%" valign="top">

**Auto-Panel Outbound Sync**

Automatically detects **3x-ui / x-ui**, **Marzban**, **PasarGuard**, and **Marzneshin** — creating, updating ports, and removing `HideRoute-<CODE>` outbounds automatically (with auto-backup before every write).

</td>
</tr>
</table>

<br/>

<img src=".github/sections/preview.svg" width="380" alt="Interactive Panel" />

<div align="center">
  <img src=".github/panel-preview.svg" width="98%" alt="HideRoute Interactive Panel" />
</div>

<br/>

<img src=".github/sections/features.svg" width="380" alt="Features" />

<table>
<tr>
<td valign="top" width="180"><b>[1] Account Login</b></td>
<td>Multi-account token manager supporting multiple Hide.me <b>Free</b> accounts (1 active node each) and <b>Paid</b> accounts (up to 10 active nodes each) with automatic slot assignment.</td>
</tr>
<tr>
<td valign="top"><b>[2] Status Dashboard</b></td>
<td>Live table displaying node state, local <code>127.0.0.1</code> port, real-time <b>CPU / RAM</b>, uptime, TX/RX traffic counters, and verified exit IPs.</td>
</tr>
<tr>
<td valign="top"><b>[3] Auto-Best Connect</b></td>
<td>Detects all available account slots, benchmarks eligible Hide.me servers for <b>0% packet loss &amp; lowest ping</b>, and connects the fastest nodes automatically.</td>
</tr>
<tr>
<td valign="top"><b>[4] Start Location</b></td>
<td>Launch one or multiple countries manually using comma, dot, or range syntax (e.g. <code>1</code>, <code>1,3,5</code>, or <code>1.4.8</code>).</td>
</tr>
<tr>
<td valign="top"><b>[5] Stop Location</b></td>
<td>Stop specific nodes by ID or type <code>all</code> to gracefully shut down every active location.</td>
</tr>
<tr>
<td valign="top"><b>[6] Change IP (Rotate)</b></td>
<td>Switch an active country to a fresh exit IP with live ping &amp; City/Datacenter comparison table (<code>[y] Keep</code> / <code>[n] Try Next IP</code>).</td>
</tr>
<tr>
<td valign="top"><b>[7] Change Port</b></td>
<td>Reassign any location's local SOCKS5 port within the safe private range <code>40000–60000</code> with automatic VPN panel sync &amp; conflict detection.</td>
</tr>
<tr>
<td valign="top"><b>[8] Speed &amp; Ping Test</b></td>
<td>Measures real latency, end-to-end <b>Packet Loss (%)</b> inside each tunnel, Cloudflare download throughput, and live <b>City / Datacenter</b> info.</td>
</tr>
<tr>
<td valign="top"><b>[9] Update HideRoute</b></td>
<td>One-click self-update directly from GitHub while keeping all your saved accounts, ports, and active nodes intact.</td>
</tr>
<tr>
<td valign="top"><b>[10] Uninstall</b></td>
<td>Zero-residue cleanup of all namespaces, systemd units, synced panel outbounds, firewall rules, tokens, and the global <code>hm</code> command.</td>
</tr>
</table>

<br/>

<img src=".github/sections/locations.svg" width="380" alt="Supported Locations" />

**Free Locations (8)**

| ID | Flag | Country | Port | ID | Flag | Country | Port |
| :---: | :---: | :--- | :---: | :---: | :---: | :--- | :---: |
| `1` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1f3-1f1f1.svg" width="20" alt="NL" /> | Netherlands (`NL-FREE`) | `41101` | `5` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1ec-1f1e7.svg" width="20" alt="GB" /> | United Kingdom (`UK-FREE`) | `41105` |
| `2` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1e9-1f1ea.svg" width="20" alt="DE" /> | Germany (`DE-FREE`) | `41102` | `6` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1eb-1f1f7.svg" width="20" alt="FR" /> | France (`FR-FREE`) | `41106` |
| `3` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1fa-1f1f8.svg" width="20" alt="US" /> | USA East (`US-E-FREE`) | `41103` | `7` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1eb-1f1ee.svg" width="20" alt="FI" /> | Finland (`FI-FREE`) | `41107` |
| `4` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1fa-1f1f8.svg" width="20" alt="US" /> | USA West (`US-W-FREE`) | `41104` | `8` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1e8-1f1ed.svg" width="20" alt="CH" /> | Switzerland (`CH-FREE`) | `41108` |

**Pro / Paid Locations (12)**

| ID | Flag | Country | Port | ID | Flag | Country | Port |
| :---: | :---: | :--- | :---: | :---: | :---: | :--- | :---: |
| `9` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1f3-1f1f1.svg" width="20" alt="NL" /> | Netherlands (`NL`) | `41109` | `15` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1eb-1f1f7.svg" width="20" alt="FR" /> | France (`FR`) | `41115` |
| `10` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1e9-1f1ea.svg" width="20" alt="DE" /> | Germany (`DE`) | `41110` | `16` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1f8-1f1ea.svg" width="20" alt="SE" /> | Sweden (`SE`) | `41116` |
| `11` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1ec-1f1e7.svg" width="20" alt="GB" /> | United Kingdom (`UK`) | `41111` | `17` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1e8-1f1ed.svg" width="20" alt="CH" /> | Switzerland (`CH`) | `41117` |
| `12` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1fa-1f1f8.svg" width="20" alt="US" /> | USA East (`US-E`) | `41112` | `18` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1f9-1f1f7.svg" width="20" alt="TR" /> | Turkey (`TR`) | `41118` |
| `13` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1fa-1f1f8.svg" width="20" alt="US" /> | USA West (`US-W`) | `41113` | `19` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1ef-1f1f5.svg" width="20" alt="JP" /> | Japan (`JP`) | `41119` |
| `14` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1e8-1f1e6.svg" width="20" alt="CA" /> | Canada (`CA`) | `41114` | `20` | <img src="https://cdn.jsdelivr.net/gh/twitter/twemoji@14.0.2/assets/svg/1f1f8-1f1ec.svg" width="20" alt="SG" /> | Singapore (`SG`) | `41120` |

<br/>

<img src=".github/sections/install.svg" width="380" alt="Quick Install" />

**Supported OS: Ubuntu 20.04 / 22.04 / 24.04 & Debian 11 / 12 (`x86_64` & `ARM64`).**

**1. Create a Hide.me account** — sign up for a free account at [hide.me](https://hide.me/en/pricing) (or use an existing account).
- **Free account:** supports **1 active location** at a time with Hide.me's free-tier speed cap of **~10 Mbps per location**. Want more locations or combined bandwidth? Simply add multiple free accounts in HideRoute.
- **Paid / Pro account:** supports up to **10 active locations** simultaneously on a single account with **uncapped full speed** (hundreds of Mbps depending on your VPS).

**2. Install HideRoute on your Linux server:**

```bash
git clone https://github.com/icubaby/HideRoute.git
cd HideRoute
sudo bash scripts/install.sh
```

**3. Launch the panel and login:**

```bash
hm
```

- Select **`[1] Account Login`** → **`[1] Login / Add New Hide.me Account`** and enter your Hide.me username & password.
- Select **`[3] Auto-Best Connect`** to automatically connect to the fastest 0% packet-loss location(s), or **`[4] Start Location`** to pick a country manually.
- Select **`[2] Status Dashboard`** to view your active local SOCKS5 port (e.g. `127.0.0.1:41101`) and live Exit IP.

**4. Connect your proxy panel (Auto-Synced or Manual Outbound):**

> [!IMPORTANT]
> **Auto-Sync:** If **3x-ui / x-ui**, **Marzban**, **PasarGuard**, or **Marzneshin** is installed on the same server, HideRoute automatically creates, updates ports, and cleans up **`HideRoute-<CODE>`** outbounds for you.
>
> Every HideRoute SOCKS5 port is strictly bound to **`127.0.0.1`** (loopback only) and is **never** exposed to the public internet. For standalone setups, plug it into any panel or outbound config:

```json
{
  "tag": "HideRoute-NL-FREE",
  "protocol": "socks",
  "settings": {
    "servers": [
      {
        "address": "127.0.0.1",
        "port": 41101
      }
    ]
  }
}
```

<br/>

<img src=".github/sections/architecture.svg" width="380" alt="Architecture" />

```text
HideRoute/
├── .github/
│   ├── banner.svg           Hero banner
│   ├── panel-preview.svg    Interactive CLI panel mockup
│   ├── badges/              Custom neobrutalist SVG badges
│   └── sections/            Custom neobrutalist section headers
├── bin/
│   └── hm                   Global CLI entrypoint (/usr/local/bin/hm)
├── core/
│   ├── common.sh            ANSI theme engine & helpers
│   ├── netns.sh             Isolated namespace + hide.me + microsocks runner
│   └── service.sh           Systemd lifecycle, Auto-Best engine & dashboard
├── modules/
│   ├── accounts.sh          Multi-account login & token vault
│   ├── locations.sh         Free & Pro location registry
│   ├── panel_sync.sh        Auto outbound sync (3x-ui, Marzban, PasarGuard, Marzneshin)
│   ├── tools.sh             Speedtest, packet loss check & self-updater
│   ├── uninstall.sh         Zero-residue clean uninstaller
│   └── watchdog.sh          Background fixed-location auto-reconnect
├── scripts/
│   └── install.sh           One-click Ubuntu / Debian installer
├── LICENSE                  Strict Proprietary License (All Rights Reserved)
└── README.md
```

<br/>

<img src=".github/sections/stars.svg" width="380" alt="Star History" />

<a href="https://www.star-history.com/#icubaby/HideRoute&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/chart?repos=icubaby/HideRoute&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/chart?repos=icubaby/HideRoute&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/chart?repos=icubaby/HideRoute&type=Date" width="80%" />
  </picture>
</a>

<br/>
<br/>

<img src=".github/sections/support.svg" width="380" alt="Support the Project" />

**Countless late nights and a lot of coffee went into this.** If HideRoute powers your setup, a small crypto tip goes straight back into keeping it fast, lightweight, and free for everyone.

<table>
  <tr>
    <td align="center" width="180"><img src=".github/badges/coin-btc.svg" alt="Bitcoin" height="36" /></td>
    <td><code>bc1qx48j9lj989y5c9z8ewpgul2ed69mr50j97a0sk</code></td>
  </tr>
  <tr>
    <td align="center"><img src=".github/badges/coin-eth.svg" alt="Ethereum" height="36" /></td>
    <td><code>0xF2ba522fD846F83D84131D433f56F885740cFc47</code></td>
  </tr>
  <tr>
    <td align="center"><img src=".github/badges/coin-ltc.svg" alt="Litecoin" height="36" /></td>
    <td><code>ltc1qh6y8ld27fdleuy3r7gykxxg38rkawl7adzc0dw</code></td>
  </tr>
  <tr>
    <td align="center"><img src=".github/badges/coin-ton.svg" alt="TON" height="36" /></td>
    <td><code>UQBGN4jXPW44cWQ20EGWqX7sU6K4RlYbnolc3IHoT3UWtmvW</code></td>
  </tr>
</table>

<br/>

<img src=".github/sections/license.svg" width="380" alt="License & Copyright" />

**HideRoute is proprietary software. © 2026 icubaby — all rights reserved.**

It is published strictly for personal, non-commercial self-hosting on your own Linux server. The following actions are **strictly prohibited** without prior signed written permission:

- Copying, mirroring, or republishing this repository or any part of it on GitHub, Telegram, or third-party platforms.
- Selling, reselling, bundling, or commercially exploiting HideRoute or any derivative work.
- Modifying, white-labeling, rebranding, or removing any **HideRoute** attribution, logos, or copyright notices.
- Claiming authorship of the project.

Unauthorized use or redistribution will result in immediate **DMCA takedown enforcement** and legal action.

<br/>

<div align="center">

<a href="LICENSE"><img src=".github/badges/license.svg" alt="All Rights Reserved" height="42" /></a>

</div>
