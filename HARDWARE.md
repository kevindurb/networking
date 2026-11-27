# Hardware Inventory

_Last verified: 2026-11-27. Method: read-only probing from the workstation and the router (`192.168.1.1` / tailnet `100.124.132.94`) — ping, port scans, HTTP(S) headers/login pages, DHCP leases, router neighbor table, SSH banners — plus `gatus.beaver-cloud.ts.net` (the monitoring instance), which is the source of truth for device **names** and is referenced throughout. No credentials were used; nothing was configured or changed._

Scope: network hardware only (router, travel router, APs, switches, controller). Server/desktop inventory lives elsewhere.

**Headline finding: the repo overstates what it manages.** The only thing this repo actually manages today is the router. The `aps.yml` playbook and `ap_*` roles have never managed the APs — they're speculative drafts for a future OpenWrt conversion, not a record of the present. All three APs run stock TP-Link/Omada firmware. Three HPE switches exist on the LAN that are not in the repo or the docs. The travel router is unverifiable while powered off.

## Router

| | |
|---|---|
| Role | Edge router / firewall / DNS / DHCP / Tailscale exit node |
| Hardware | Generic x86/64 box, Intel Celeron J1900 (4 cores @ 1.99 GHz), ~8 GB RAM, no Wi-Fi, DMI strings blank ("Default string") |
| NICs | 4x 1GbE: `eth0` LAN (`40:62:31:13:48:bf`, in `br-lan`), `eth1` WAN (`40:62:31:13:48:c0`), `eth2`/`eth3` present but unused |
| OS | OpenWrt 25.12.0 r32713-f919e7899d (x86/64, kernel 6.12.71, apk), rootfs on ext4, ~22 MB free on `/` |
| Addresses | LAN `192.168.1.1/16` on `br-lan`; WAN `100.117.226.124/20` (DHCP, gateway 100.117.224.1, T-Mobile fiber); Tailscale `100.124.132.94` (subnet router for 192.168.0.0/16, exit node) |
| Hostname | `router` |
| Uptime at check | ~7 days |
| Managed by | **This repo** (`just run`, `router.yml`). SSH: LAN dropbear does not accept this workstation's key — use the tailnet address `100.124.132.94` (Tailscale SSH) |
| Web | LuCI on 80/443 (not verified functionally) |

## Travel router — GL.iNet GL-AXT1800 ("Slate AX")

| | |
|---|---|
| Role | Travel router (as named in the repo inventory) |
| Hardware | GL.iNet GL-AXT1800 (Wi-Fi 6, dual-band) |
| OS | Ships with GL.iNet firmware (OpenWrt-based). Drift vs this repo **unknown** |
| Status | **Offline / not verifiable.** Not in DHCP leases, did not answer ping or ARP. No IP recorded anywhere in the repo; GL.iNet factory default is 192.168.8.1 (no answer — device appears powered off or elsewhere) |
| Managed by | This repo *in theory* (`travel-router` in `ansible/inventory/prod.yml`, root SSH, **no `ansible_host` set**) — never actually provisioned by it as far as the git history shows |
| Notes | In `prod.yml` with no address and a stale comment-free entry. Needs physical access to inventory: firmware version, config drift, and whether it should converge on this repo at all |

## Access points

All three APs are running **stock TP-Link/Omada firmware**, not OpenWrt. Evidence on each: TP-Link HTTPD (`Server: TP-LINK HTTPD/1.0`), cert `CN=omadaeap.net` (self-signed, 2019–2039), and an unauthenticated `POST /data/login.json` returning the model as `dutMode`. The repo's `aps.yml` / `ap_*` roles are **unapplied drafts** — they have never managed these devices (SSH/telnet are closed; the playbook assumes OpenWrt + dropbear). The Omada-managed config (SSID, channels, roaming) lives in the controller, not in this repo.

> Note: the gatus checks label these endpoints `Garage AP` (.2 = south-ap), `Basement AP` (.3 = north-ap) and `Backyard AP` (.4 = backyard-ap). The names predate the current north/south naming and live in the k8s cluster, not this repo — they should be renamed there or simply ignored.

| | south-ap | north-ap | backyard-ap |
|---|---|---|---|
| Model | EAP245 | EAP245 | **EAP110-Outdoor** |
| IP | 192.168.1.2 | 192.168.1.3 | 192.168.1.4 |
| MAC | 98:da:c4:65:32:bc | c0:c9:e3:4c:78:de | b4:b0:24:0d:53:62 |
| Firmware | TP-Link Omada (stock) | TP-Link Omada (stock) | TP-Link Omada (stock) |
| PoE | 802.3af/at, ~12.3 W | 802.3af/at, ~12.3 W | **24 V passive PoE** (per docs; not standard PoE) |
| Managed by | Omada controller | Omada controller | Omada controller (presumably) |
| In repo? | Only as an aspirational `aps` group entry — never applied | Same | **No** — only mentioned in `docs/10g-backbone-upgrade-plan.md` |

The repo's AP material (static OpenWrt addresses/channels 1/36 and 11/149, `ap_wireless` roles, vault-encrypted SSID/PSK, `serial: 1` playbook) is a **design sketch for a possible future OpenWrt conversion**, not a description of a working setup. None of it has been applied.

## Omada controller

| | |
|---|---|
| Where | `https://192.168.42.22:8043` (also 8843→8043), self-hosted **software controller**, version **6.3.0.112**, API v3, `omadacId 24ecb0e902e2e42c6766fc3c06419d46`, registered to Omada Cloud (`omada.tplinkcloud.com`) |
| Host | Runs on **drone-02** (`192.168.42.22`, HPE OUI `80:e8:2c:25:93:d0`) — gatus monitors it as the in-cluster service `omada-app-service.omada` (namespace `omada`), so it is a k8s workload on drone-02 (hostNetwork or LB-type VIP; mechanism unverified) |
| Role | Manages the three APs above (presumed — unauthenticated endpoints only; adoption state not verified) |
| Managed by | The k8s cluster (manifests not in this repo — gatus runs from the same cluster); Omada site config itself is not in git |

## ISP / WAN

- **T-Mobile fiber, 1 Gbps / 1 Gbps** today; >1 Gbps service is the trigger for the deferred "DAC to an upgraded router" step.
- WAN interface `eth1` holds `100.117.226.124/20`, gateway `100.117.224.1` (VRRP-style virtual MAC `00:00:5e:00:01:0a`). The `100.64.0.0/10` range this falls in is carrier-grade NAT space — consistent with T-Mobile service; public inbound reachability is presumably via Tailscale, not the WAN address.
- The old Motorola cable modem is gone; the 10G-plan “cable's upstream limit / DOCSIS 4.0” reasoning is moot.

## Switches (present on LAN, and now the settled design)

All three are HPE OfficeConnect **2530** series, **obtained free** — they replace the purpose-bought 10G gear in `docs/10g-backbone-upgrade-plan.md`, but the SFP+ parts of that plan survive: each switch has 2× SFP+ (10G-capable) ports, and the fiber/DAC topology is still the intent. "HP" telnet banner, `Software revision YA.16.11.0002`, SSH (Mocana 6.3) + telnet + `eHTTP v2.0` web on port 80 (HTTPS/443 **closed**). They are not in the repo or the docs.

Gatus names (from `gatus.beaver-cloud.ts.net`, group `switches`):

| IP | Gatus name | Model | MAC | Ports |
|---|---|---|---|---|
| 192.168.1.11 | **tor-switch-01** | HP J9855A — 2530-48G-2SFP+ | e0:07:1b:b9:fe:80 | 48× 1G + 2× SFP+ |
| 192.168.1.12 | **core-switch-01** | HP J9855A — 2530-48G-2SFP+ | e0:07:1b:b9:4f:c0 | 48× 1G + 2× SFP+ |
| 192.168.1.13 | **poe-switch-01** | HP **J9773A — 2530-24G-PoEP** | 28:80:23:5e:d5:c0 | 24× 1G **PoE+** + 2× SFP+ |

Presumed roles (from gatus names; cabling unverified — needs a rack visit): **core-switch-01** = main/core, **tor-switch-01** = rack-top-of-rack next to the cluster, **poe-switch-01** = PoE closet switch for APs/cameras.

They replace the LGS328C/MPC purchase in `docs/10g-backbone-upgrade-plan.md` (rewritten 2026-11-27 around these switches). What remains of the 10G plan, per owner:

- **Fiber run core-switch-01 ↔ tor-switch-01** — still planned (10G over the 2530s' SFP+ ports).
- **DAC to `drone-04`** (= `192.168.42.24`, the ASRock-OUI cluster node) — still planned.
- **DAC to an upgraded router** — explicitly deferred until there is internet service >1 Gbps; current T-Mobile fiber is 1/1 Gbps, so the router stays on 1G for now.

Cable types/optics for these runs are undecided (the plan's FS optics/LC-duplex OM4 shopping list no longer maps cleanly onto 2530 SFP+ ports). **Cabling and port maps need a rack visit.** Note: each 2530 has only 2× SFP+, so the fiber uplink + drone-04 DAC will consume every SFP+ port on the TOR — port budget is tight.

## Compute / cluster (from gatus)

Kubernetes cluster at `192.168.42.0/24`. Node names from gatus (group `nodes`):

| Node | IP | MAC / OUI | Notes |
|---|---|---|---|
| unimatrix-01 | 192.168.42.11 | 10:dd:b1:a9:75:08 (Apple) | k8s node |
| unimatrix-02 | 192.168.42.12 | 10:dd:b1:d2:74:36 (Apple) | k8s node |
| unimatrix-03 | 192.168.42.13 | 10:dd:b1:e3:27:bd (Apple) | k8s node |
| drone-01 | 192.168.42.21 | 80:e8:2c:22:87:a3 (HPE) | k8s node |
| drone-02 | 192.168.42.22 | 80:e8:2c:25:93:d0 (HPE) | k8s node; **hosts the Omada controller** (and all three answer on 22/9090) |
| drone-03 | 192.168.42.23 | 80:e8:2c:25:95:26 (HPE) | k8s node; gatus itself runs here (`nodeSelector: drone-03`) |
| drone-04 | 192.168.42.24 | 70:85:c2:c4:bf:dd (ASRock) | k8s node; **DAC target in the 10G plan** |

- API VIP at `192.168.42.1` (kube-vip-style; not currently in the ARP table).
- `kubelet` probes exist per node in gatus; node hardware beyond OUI is unverified (RAM/disk/GPU unknown).

## Cameras / endpoints (from gatus)

| Name | Address | Notes |
|---|---|---|
| Doorbell Camera | 192.168.50.1 | OUI Shenzhen Phaten Tech (`bc:fd:0c:…`) |
| Garage Camera | 192.168.50.2 | OUI Reolink (`ec:71:db:…`) |
| garage-relay | 192.168.137.1 | ESPHome (api+mqtt, tcp/6053) |
| master-bedroom-switches | 192.168.137.2 | ESPHome |
| kitchen-lamp | 192.168.137.4 | ESPHome |
| living-room-lamp | 192.168.137.5 | ESPHome |
| sprinkler-controller | 192.168.137.6 | ESPHome |

(`192.168.137.x` and `192.168.50.x` live on segments beyond `br-lan`'s primary /16 — seen via the router's neighbor table and gatus. `office-lights` (192.168.137.3) exists in the gatus config but is commented out/disabled.)

## Other network-relevant observations

- **Motorola cable modem** — removed; service is now T-Mobile fiber 1/1 Gbps (see ISP/WAN section).
- **"Dell 48-port 1GbE switch"** — **decommissioned** (confirmed). The two HPE 2530-48G units are the free replacements.
- ESPHome/cameras previously listed here are now identified — see “Cameras / endpoints”.
- Third AP is PoE-powered by a 24 V **passive** injector (per the half-superseded 10G plan doc); it will not work on standard PoE ports, so the injector must stay (or the AP get replaced) regardless of switch design.

## Repo vs reality — what “manage all of it with this repo” would require

1. **APs (3):** today they are Omada-only and this repo manages none of them. If the goal is repo-managed APs, the real options are: re-flash to OpenWrt and finish `aps.yml` (then the existing roles become starting points rather than dead weight), manage Omada via its API/controller config backup, or formally scope the APs out. The EAP110 is not in the repo at all.
2. **Travel router:** power it on, discover its address, decide OpenWrt vs GL firmware, then either add a working playbook target or drop it from inventory.
3. **Switches (3× HPE 2530):** nothing exists for them. Options: Ansible over SSH (2530 supports CLI; community.general has `hp_comware`/`procurve`-ish modules — 2530 is “ProVision”, `aruba.procurve`/`community.network`… needs checking) or declarative config via CLI backup/restore. PoE port config on the 24G-PoEP matters once APs move to it.
4. **Omada controller:** decide whether it stays (then document it and back up its config/site export) or goes (re-flash path above).
5. **10G plan doc** — rewritten 2026-11-27 around the free HPE 2530s, T-Mobile fiber 1/1 as the WAN ceiling, and the surviving items (main↔TOR fiber, `drone-04` DAC, deferred router DAC). Its open-questions list is the current to-do for the backbone work.
6. `README.md` “Access points” section and `ansible/inventory/prod.yml` comments (“TP-Link EAP245 v3 running OpenWrt, managed by aps.yml”) describe the aspirational state as if it were real — misleading as written; worth annotating or rewriting.
7. ~~`prod.yml` had the two EAP245s swapped~~ **Resolved 2026-11-27 by physical test**: north-ap unplugged at the switch → `192.168.1.3` went dark, confirming north-ap = .3, south-ap = .2 (the original repo mapping). `backyard-ap` added for `.4`; misleading "OpenWrt/managed by aps.yml" comment replaced with an unapplied-draft note. Gatus endpoint names for the APs are stale aliases (`Garage AP`/`Basement AP`) living in the cluster, not this repo. `README.md`'s AP section still shows stale channel/comment text but its `.2`=south / `.3`=north mapping is correct.

## Quick reference

| Device | Address | Access | Managed by | Repo state |
|---|---|---|---|---|
| Router | 192.168.1.1 / 100.124.132.94 | SSH (tailnet), LuCI 80/443 | This repo | In sync (presumably; playbook not run just now) |
| Travel router (GL-AXT1800) | unknown (offline) | — | This repo (claimed, never exercised) | Draft/inventory stub only |
| south-ap (EAP245) | 192.168.1.2 | Omada HTTPS/443 | Omada controller | Draft only, never applied |
| north-ap (EAP245) | 192.168.1.3 | Omada HTTPS/443 | Omada controller | Draft only, never applied |
| backyard-ap (EAP110-Outdoor) | 192.168.1.4 | Omada HTTPS/443 | Omada controller | Absent |
| Omada controller (on drone-02, in-cluster) | 192.168.42.22:8043 | HTTPS | Kubernetes (no gitOps repo seen) | Absent |
| tor-switch-01 (2530-48G-2SFP+) | 192.168.1.11 | Telnet/SSH/HTTP | Unknown | Absent |
| core-switch-01 (2530-48G-2SFP+) | 192.168.1.12 | Telnet/SSH/HTTP | Unknown | Absent |
| poe-switch-01 (2530-24G-PoEP) | 192.168.1.13 | Telnet/SSH/HTTP | Unknown | Absent |
| drone-01/02/03 (HPE) | 192.168.42.21–.23 | SSH | Kubernetes | Not network gear; noted for DAC plan |
| drone-04 (ASRock) | 192.168.42.24 | SSH | Kubernetes | Not network gear; DAC target in 10G plan |
| k8s API VIP | 192.168.42.1 | — | Kubernetes | n/a |
| WAN / ISP | T-Mobile fiber 1/1 Gbps, WAN `100.117.226.124/20` via `eth1` | — | T-Mobile (CGNAT-looking range) | n/a |
