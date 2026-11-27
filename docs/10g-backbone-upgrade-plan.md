# 10G Backbone Upgrade — Revised Plan

**Prepared:** 2 November 2026 · **Revised:** 27 November 2026
**Supersedes:** the 2 Nov 2026 version of this document
**Status:** Switch hardware is final (HPE 2530s, free). Cabling not yet run. Several sub-projects carried over from the old draft are unconfirmed — see Open Questions.

---

## 1. What changed since the first draft

The first draft assumed we would *buy* 10G switching (Linksys LGS328C / LGS328MPC) and a cable-modem WAN upgrade. Reality since then:

- **Switches arrived — free.** Two **HPE OfficeConnect 2530-48G-2SFP+** (J9855A) and one **2530-24G-PoEP** (J9773A, 24×1G PoE+). These replace the LGS328C/MPC purchases entirely. Each has **2× SFP+** (10G-capable).
- **The Dell 48-port 1G switch is decommissioned** — the 2530s are its replacement.
- **ISP is now T-Mobile fiber, 1 Gbps / 1 Gbps** — the Motorola cable modem and the whole DOCSIS/upstream discussion are gone. >1 Gbps service is the trigger for the router phase; none exists today.
- The 10G core is now purpose-constrained: **2 SFP+ per switch**. The old "4× SFP+ core with spare" topology no longer exists.

What survives from the first draft, confirmed by the owner:

1. **Fiber run from the main switch to the TOR switch** (10G).
2. **DAC to `drone-04`** — identified via gatus: a k8s node at `192.168.42.24` (ASRock OUI `70:85:c2`). NIC, free slot, and traffic plan still unverified.
3. **Router DAC — deferred** until >1 Gbps WAN service exists.

## 2. Current state (as of 2026-11-27)

| Piece | State |
|---|---|
| ISP | T-Mobile fiber, 1/1 Gbps. WAN `100.117.226.124/20` on router `eth1`, gw `100.117.224.1` |
| Router | OpenWrt 25.12.0, x86 Celeron J1900, 4×1G NICs, LAN `192.168.1.1/16`. No 10G path today |
| LAN | Flat `192.168.0.0/16`, 1 GbE everywhere |
| Switches | 3× HPE 2530, named by gatus: `core-switch-01` `192.168.1.12` (48G-2SFP+), `tor-switch-01` `192.168.1.11` (48G-2SFP+), `poe-switch-01` `192.168.1.13` (24G-PoEP). Physical locations, cabling, port map **unverified** |
| Storage | Storage node, 1 GbE, contended by workers (carried over from draft 1 — unverified current state) |
| k8s | Cluster on `192.168.42.0/24`: `unimatrix-01..03` (`.11`–`.13`, Apple OUI), `drone-01..04` (`.21`–`.24`; 01–03 HPE OUI, **drone-04 = ASRock OUI**). `drone-02` hosts the Omada controller in-cluster; `drone-03` runs gatus. API VIP `192.168.42.1` |
| APs | 3× Omada (2× EAP245 + EAP110-Outdoor), powered today — PoE source per-AP unknown; EAP110-Outdoor is **24 V passive**, never standard PoE |

HPE 2530 management reality check: SSH (Mocana), telnet, and an `eHTTP` web UI on port 80 only; HTTPS closed; firmware `YA.16.11.0002`. No modern API. Config backup/restore is CLI/TFTP. No OpenWrt path (unlike the LGS328C in draft 1).

## 3. Target topology

```
T-Mobile fiber 1/1 Gbps
        │
   [Router]  (1G, unchanged for now)
        │ 1G
   [core-switch-01 — 2530-48G-2SFP+ .12]  ← core/main; SFP+1 = fiber to TOR
        │ 10G fiber (OM4, LC duplex, 10GBASE-SR)
        ▼
   [tor-switch-01 — 2530-48G-2SFP+ .11]   ← SFP+1 = fiber from core; SFP+2 = DAC to drone-04
        ├── k8s nodes / storage / friend's box (1G)
        └── DAC → drone-04 (192.168.42.24, 10G)

   [poe-switch-01 — 2530-24G-PoEP .13]    ← APs + cameras; uplinked 1G to core (unconfirmed)
```

Names per gatus. Whether the PoE switch hangs off the core switch, the TOR, or the router is unverified — confirm during the rack visit.

**Port budget warning:** each 2530 has exactly 2 SFP+. Fiber uplink + drone-04 DAC consumes both SFP+ on the TOR. The main switch's second SFP+ could host a standby fiber (RSTP) at the cost of having no spare — decide deliberately.

## 4. Work items

### Phase 0 — Bench & verify (no spend)
- [ ] Rack survey: which 2530 is where (gatus names: `core-switch-01` .12, `tor-switch-01` .11, `poe-switch-01` .13), current cabling, what the free 48G units were doing before install
- [ ] Cable the main↔TOR path question: is there conduit/pull path for fiber like the old plan assumed? Measure run length; add ~2 m service loop per end
- [ ] Confirm TOR candidate can live next to nodes; drone-04 = `192.168.42.24` confirmed as k8s node (ASRock) — now confirm its NIC (10G-capable? SFP+ slot free?), and its 1G vs 10G addressing plan
- [ ] Verify 2530 SFP+ compatibility: 2530s are picky about optics/DACs — use HPE-coded or known-compatible 10GBASE-SR SFPs and an SFP+ DAC listed for 2530s, or link may not come up
- [ ] Take config backups of all three switches (TFTP) before touching anything
- [ ] Set unique hostnames/passwords on switches; telnet off (SSH only); SNMP read-only if used
- [ ] PoE budget check on the main switch: 2× EAP245 (~12.3 W each) + EAP110-Outdoor does **not** negotiate PoE (keep its 24 V passive injector) + RLC-810A (≤12 W) ≈ 37 W of the 2530-24G-PoEP budget — fine
- [ ] Router SSH/Tailscale confirmed for remote sanity checks during cutover

### Phase 1 — Fiber main ↔ TOR
- 1× OM4 (or equivalent) LC-duplex run
- 2× 10GBASE-SR SFP+ (HPE-compatible)
- Verify 10G link on both ends; label both ends; document port map
- Jumbo frames stay OFF (flat subnet; see §6)

### Phase 2 — DAC to drone-04
- 1× passive SFP+ DAC, length per rack layout (measure first)
- Confirm link at 10G; confirm drone-04's traffic path improves what it's meant to improve (storage/backup/cluster traffic — TBD)

### Phase 3 — Deferred: router >1G
**Not scheduled; gated on ISP offering >1 Gbps.** If it happens: router needs an SFP+ NIC (used ConnectX-3/X520, $20–45) and the DAC to the main switch; note the Celeron J1900 will not route more than ~1–2 Gbps and NAT at multi-gig rates may need a different box — revisit then, don't pre-buy.

### Explicitly dead from draft 1
- LGS328C / LGS328MPC purchases and bench-test checklists
- LGS328C OpenWrt/serial-flash runbook (2530s stay on stock HPE firmware)
- Motorola modem / DOCSIS / "Phase 5 WAN upgrade"
- Purchase of the CSS610 desk switch / desktop NIC (desk setup untouched — unconfirmed whether still wanted; see Open Questions)

## 5. Carried over from draft 1 (still believed relevant)

- **Flat L2, MTU 1500 everywhere.** No jumbo frames — would have to be end-to-end on every device including all house traffic. Accept it.
- **Same-subnet multi-homing on the storage node** (if its 10G NIC plan proceeds): `arp_ignore=1` / `arp_announce=2`, pin `--node-ip` to the 1G address, bind the NVMe-oF portal (or NFS export) to the 10G address, address it by IP. Expect occasional 1G-speed flows; that's the known trade, not a fault.
- **No LACP across the two switches; RSTP standby or nothing.** Without LACP there's no aggregate; a second fiber is a failover, not bandwidth.
- **Storage node PCIe slot check** — x4 electrical minimum for a 10G NIC.
- **EAP110-Outdoor stays on its 24 V passive injector** until replaced; it is not PoE-switch-compatible.

## 6. Cost (revised)

| Item | Est. |
|---|---|
| Switches | $0 (free, already in hand) |
| OM4 LC-duplex fiber (~30 m) | ~$25–30 |
| 2× 10GBASE-SR SFP+ (HPE-compatible) | ~$20–50 ea |
| DAC for drone-04 (3 m) | ~$15–25 |
| Fiber tester/VFL | ~$20 (optional) |
| **Total** | **~$60–125** |
| Deferred: router SFP+ NIC | ~$20–45 (only if ISP >1G) |

## 7. Open questions for the owner

1. Gatus names say `core-switch-01` (.12) is the main switch and `tor-switch-01` (.11) the TOR — confirm physically, and confirm where `poe-switch-01` (.13) hangs (core or TOR), and what the APs/cameras plug into today.
2. `drone-04` (`192.168.42.24`, ASRock): what role in the cluster (control plane? worker? storage?), does it have a free SFP+/NIC slot, and what traffic does the DAC serve?
3. Does the desk-switch phase (CSS610 / desktop 10G) survive, or is everything converging on `drone-04`?
4. Storage node 10G NIC: still wanted, and is NVMe-oF still the target?
5. Second fiber (RSTP standby) vs keeping that SFP+ free — which do you want?
6. Fiber path: is there existing conduit, or is this a new pull (attic/crawlspace)?
7. Should this doc or the APs/switches Ansible coverage come first after the physical work?

## 8. Risks

| Risk | Mitigation |
|---|---|
| 2530 rejects third-party optics/DACs | Buy HPE-coded or explicitly 2530-compatible transceivers; verify against HPE quickspecs before ordering |
| Only 2 SFP+ per switch — no spare after fiber + drone-04 DAC | Accept, or drop the drone-04 DAC to the main switch if it makes port sense; document final port map |
| Free units = unknown hardware history | Phase 0 bench test: all ports, PoE under load, fan noise, config reset, backup before deploy |
| T-Mobile 1G ceiling | 10G LAN only pays off for LAN/storage traffic; don't expect internet gains |
| Flat subnet + 10G | Same MTU/multi-homing caveats as draft 1 — unchanged |
| Config drift on free, unmanaged-gear-adjacent 2530s | TFTP config backups after every change; store in this repo or a safe place (not in git if it contains SNMP strings) |

## 9. Relation to this repo

Nothing here is implemented in Ansible yet. When the physical work lands, the repo will need: switch config backup/restore (or at minimum documented TFTP procedure), updated `HARDWARE.md`, and the AP/switch management question settled (Omada vs re-flash; 2530 CLI-vs-nothing). The old draft's claim that "OpenWrt is on the 2530" is wrong — 2530 is stock HPE forever.
