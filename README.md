# aTrust Surge Bridge

[![CI](https://github.com/hhh2210/atrust-surge-bridge/actions/workflows/ci.yml/badge.svg)](https://github.com/hhh2210/atrust-surge-bridge/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)

Run the Sangfor aTrust VPN client inside a small Colima VM on macOS, so it no
longer conflicts with Surge Enhanced Mode. Surge stays the only tunnel on your
Mac and sends just the campus traffic you choose to aTrust through a
loopback-only SOCKS5 proxy. Built for and tested at HITSZ (Harbin Institute of
Technology, Shenzhen) on Apple Silicon.

在 macOS 上把深信服 aTrust（哈工大深圳校园 VPN）隔离进 Colima 虚拟机，与 Surge
增强模式共存：只有指定的校内资源走 aTrust，其余流量照常走 Surge。
[中文说明](#中文说明)

## Why

The native aTrust client and Surge Enhanced Mode both create a virtual network
interface on macOS, and both claim FakeIP routes in `198.18.0.0/16`. With both
running, aTrust takes over routes Surge depends on, and ordinary browsing drops
along with everything else Surge proxies. This project keeps aTrust's tunnel,
FakeDNS mapping, login browser and device state inside an isolated Linux VM and
publishes only loopback ports to the host.

```text
Browser / SSH
      │
      ▼
Surge Enhanced Mode
      │
      ├── on campus:  DIRECT
      │
      └── off campus: 127.0.0.1:1080 ── Colima VM ── aTrust ── HITSZ intranet
```

## Features

- Coexists with Surge Enhanced Mode: aTrust never adds a host tunnel or route.
- Split routing through one Surge policy group. `hitsz up` points it at the
  bridge after a real request to the campus site succeeds; `hitsz down` returns
  it to `DIRECT` and verifies the switch before stopping the VM.
- Quick restarts. With a valid campus SSO session, a cold `hitsz up` took about
  26 seconds on an Apple Silicon Mac, and about 2 seconds when the bridge was
  already running.
- Login state survives restarts. Cookies, device identity and the seven-day CAS
  session live in Docker volumes. When a login form does need you, noVNC opens
  within a few seconds with its VNC password already filled in.
- Fails closed. If the campus route stops working, Surge goes back to `DIRECT`,
  and every published port binds to `127.0.0.1`.
- Small footprint: 1 CPU, 1 GiB RAM and an 8 GiB sparse disk; the login browser
  is stopped once the tunnel is healthy.
- Optional SSH `ProxyCommand` that tries the direct path first, and printer
  forwarding.

## Requirements

- Apple Silicon Mac
- Surge for Mac with Enhanced Mode
- Homebrew
- A HITSZ aTrust account with access to `https://trust.hitsz.edu.cn`

## Quick start

1. Install the dependencies. `gum` is optional; without it `hitsz` prints plain
   text.

   ```bash
   brew install colima docker docker-compose docker-buildx jq gum
   ```

2. Install the `hitsz` command.

   ```bash
   git clone https://github.com/hhh2210/atrust-surge-bridge.git
   cd atrust-surge-bridge
   mkdir -p ~/.local/bin
   ln -sfn "$PWD/bin/hitsz" ~/.local/bin/hitsz
   ```

3. Add the bridge to your Surge profile. `render-surge-preview` writes a staged
   copy of your profile with the changes described in
   [Surge configuration](#surge-configuration) and validates it. It never edits
   or reloads the live profile: review the diff, apply it yourself, and reload
   Surge.

   ```bash
   ./bin/render-surge-preview
   ```

   The default source profile is
   `~/Library/Mobile Documents/com~apple~CloudDocs/surge/Ash_origin.conf`; set
   `SURGE_SOURCE` to use another one.

4. Log out of the native macOS aTrust client if it is connected, then start the
   bridge. The first run builds the container image and opens noVNC for the
   campus login.

   ```bash
   hitsz up
   ```

## Commands

| Command | What it does |
|---|---|
| `hitsz` | Interactive menu |
| `hitsz up` | Start the VM, restore or request login, then route the `HITSZ` group through aTrust |
| `hitsz login` | Reopen noVNC with the loopback VNC password filled in |
| `hitsz down` | Switch `HITSZ` back to `DIRECT`, then stop the container and VM |
| `hitsz status` | Show the route, campus health, VM, VPN and SOCKS state (read-only) |
| `hitsz printer up\|down\|status` | Repair or inspect only the printer forward |

`hitsz up` also accepts `on`, `outside` and `external`; `hitsz down` accepts
`off`, `inside` and `direct`; `hitsz login` accepts `vnc`. In an interactive
terminal the status is a color card; set `NO_COLOR=1` or `HITSZ_PLAIN=1` for
plain text.
While `hitsz up` runs, its spinner streams each startup step. When the image has
to be rebuilt, it says why and how long the build took; a rebuild can take
several minutes on a slow package mirror.

```text
╭───────────────────────────────────────╮
│  HITSZ ACCESS                         │
│  ● Campus Direct                      │
│                                       │
│    JW        HTTP 200 · DIRECT        │
│    Docker    OFF                      │
│    VPN       DISCONNECTED             │
│    SOCKS     127.0.0.1:1080 · CLOSED  │
╰───────────────────────────────────────╯
```

## Surge configuration

The bridge needs a SOCKS5 proxy, a selection group, and rules for the campus
resources you want routed through aTrust:

```ini
[Proxy]
HITSZ-aTrust = socks5, 127.0.0.1, 1080

[Proxy Group]
HITSZ = select, DIRECT, HITSZ-aTrust

[Rule]
DOMAIN,jw.hitsz.edu.cn,HITSZ
IP-CIDR,10.248.16.0/20,HITSZ,no-resolve
```

`hitsz up` and `hitsz down` change only the live selection of the `HITSZ`
group. A manual selection survives a Surge reload, which is why the group is a
`select` group rather than a `fallback` group. If your `[Proxy]` section is
assembled with `#!include`, keep the proxy in the detached `HITSZ-aTrust.dconf`
next to your profile instead of adding it inline. The HITSZ addresses above
were verified in July 2026; reconfirm them before adapting the project to
another institution.

## Configuration

| Variable | Default | Purpose |
|---|---|---|
| `SURGE_SOURCE` | iCloud `surge/Ash_origin.conf` | Profile read by `render-surge-preview` |
| `ATRUST_SITE` | `hitsz` | Bundled site profile under `sites/` |
| `NO_COLOR`, `HITSZ_PLAIN` | unset | Plain-text output |
| `HITSZ_FORCE_BUILD` | `0` | Rebuild the image even when its inputs are unchanged |
| `HITSZ_SETTLE_FOREGROUND` | `0` | Wait for the 30-second stability check instead of running it in the background |
| `HITSZ_TRUSTED_LOGIN_GRACE_SECONDS` | `30` | Longest wait for a silent login renewal before noVNC opens |
| `HITSZ_LOGIN_WAIT_SECONDS` | `180` | Longest wait for the tunnel to come up, including a manual login |
| `ATRUST_BROWSER_OFFLINE_TTL_SECONDS` | `600` | Close an abandoned login browser after this long |
| `ATRUST_GATEWAY_IP` | `219.223.250.11` | Pinned address of `trust.hitsz.edu.cn` |
| `HITSZ_STATE_DIR` | `~/.local/state/atrust-surge-bridge/hitsz` | Background check state and log |
| `HITSZ_PRINTER_DISABLED` | unset | Skip the printer forward |
| `HITSZ_SSH_DEBUG`, `HITSZ_DIRECT_PROBE_TIMEOUT` | unset, `2` | SSH path debugging and direct-probe timeout |

## Optional integrations

### Adaptive SSH

`bin/ssh-connect` is a `ProxyCommand` that uses the direct path when the SSH
server answers with a real host key, and falls back to the aTrust SOCKS
endpoint otherwise. A TCP handshake alone is not trusted, because Surge can
accept the connection locally while the destination is unreachable.

```sshconfig
Match final host 10.249.*
    ProxyCommand /absolute/path/to/atrust-surge-bridge/bin/ssh-connect %h %p
```

### Windows App / RDP

The default rules cover JW, not every campus address. Windows App connects to a
PC's IP directly and does not use the SSH `ProxyCommand`. For a PC that is
reachable through aTrust but not directly, add an exact host rule before the
generic LAN `DIRECT` rules in your Surge profile, replacing `<PC_IP>` with its
IPv4 address:

```ini
IP-CIDR,<PC_IP>/32,HITSZ,no-resolve
```

Keep the PC name, IP and saved credentials in Windows App, with no RD Gateway
unless your institution provides one. Verify the connection by opening the
remote desktop: a TCP port check alone can succeed at Surge's local listener
while the destination is unreachable. Add only verified PC hosts rather than
sending every private network through aTrust.

### Printer forwarding

If a CUPS queue named `M280nw_aTrust` points to `ipp://127.0.0.1:8631/ipp/print`,
`hitsz up` registers a user LaunchAgent that forwards loopback port 8631
through the SOCKS endpoint to `10.249.42.42:631`, and `hitsz down` removes it.
It needs `socat` with SOCKS5 support and Python 3. The commands never create a
printer queue or submit print jobs, and an unmanaged listener on port 8631 is
reported, never killed. Logs are in `~/Library/Logs/hitsz/printer.log`.

## Troubleshooting

**`hitsz up` refuses to start and mentions a native aTrust tunnel.** The native
macOS client still owns a tunnel. Log out of it; the bridge will not run a
second aTrust tunnel on the same Mac.

**noVNC opens during `hitsz up`.** The school session expired and a login form
needs you. Log in inside the noVNC window; the seven-day `rememberMe` box is
already ticked, so the next restarts within that week should not ask again.

**`hitsz status` shows `需手动登录` (manual login needed).** Automatic retries
stopped after a login stayed offline for 10 minutes. Run `hitsz login`.

**`hitsz status` shows a failed or interrupted `Settle` row.** The background
stability check did not finish cleanly. Read the log under `HITSZ_STATE_DIR`
and run `hitsz up` again.

**You pulled a version that changes `Dockerfile` or `container/`.** Run
`hitsz down` once before the next `hitsz up`; the image is rebuilt
automatically when its inputs change.

## Security

- All published ports bind to `127.0.0.1`.
- The verified HITSZ private range `10.248.0.0/15` fails closed unless it uses
  the container's aTrust interface `utun7`.
- The CAS helper extension acts only on the exact HITSZ CAS origin and the
  `https://trust.hitsz.edu.cn/passport/v1/auth/cas/` service target, never
  reads form values, and has no network permissions.
- The Docker volumes can contain cookies, device identity, session state and
  Chromium-saved passwords. Protect Colima storage as you would credentials.
- `.env`, Docker credentials, buildx state and login volumes are excluded from
  Git. Do not copy native macOS aTrust state into the container.
- This repository does not redistribute Sangfor/aTrust binaries; the image is
  built from the pinned upstream container image.

Read [SECURITY.md](SECURITY.md) before reporting a security issue.

## How it works

[docs/how-it-works.md](docs/how-it-works.md) covers the startup sequence,
login recovery, background stability checks, route rollback and the network
safety guards.

## 中文说明

macOS 上原生 aTrust 客户端和 Surge 增强模式都会创建虚拟网卡，并且都占用
`198.18.0.0/16` 的 FakeIP 路由，同时开着会导致日常上网断开。本项目把 aTrust
放进 Colima 虚拟机，只向本机暴露 `127.0.0.1` 上的 SOCKS5、HTTP 和 noVNC 端口。
Surge 通过一个 `HITSZ` 策略组决定哪些校内资源走 aTrust。

日常只用三个命令：校外 `hitsz up`，校内或不用时 `hitsz down`，查看状态
`hitsz status`。需要登录时 noVNC 会自动打开并填好 VNC 密码，在里面完成统一身份
认证即可；七天免登录已默认勾选。安装和 Surge 配置见上文
[Quick start](#quick-start) 与 [Surge configuration](#surge-configuration)。

## Acknowledgements

- [Hagb/docker-atrust](https://github.com/Hagb/docker-atrust)
- [Colima](https://github.com/abiosoft/colima)
- [Surge](https://nssurge.com/)
- [Charmbracelet Gum](https://github.com/charmbracelet/gum)

## License

MIT. The license covers this repository's original scripts and documentation,
not Sangfor/aTrust, Surge, or third-party container contents.
