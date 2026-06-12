# pbx-ext-count

Count the extensions on a [PBXware](https://www.bicomsystems.com/products/pbxware)
server over SSH — one number on standalone, a per-tenant breakdown on multi-tenant.

## Usage

```bash
./ext-count.sh              # prompts for host, user (root), port (22), password
./ext-count.sh 1.2.3.4      # host as argument, prompts for the rest
```

The password is read hidden, used only for that one SSH session, and never
written anywhere (passed to `sshpass` via an env var, so it never shows in `ps`).
Leave it blank if your SSH key is already on the box.

## Output

**Multi-tenant** — one line per tenant plus a total:

```
TENANT       NAME                         EXTENSIONS
100          Acme Corp                    8
101          Beta Industries              3
102          Internal                     2
103          Lab Tenant                   0
999          QA Sandbox                   2
-------------------------------------------------
TOTAL: 15 extensions
```

**Standalone** — a single count:

```
Extensions: 42
```

## How it counts

It counts the same thing the GUI and the `pbxware.ext.list` API count: rows in
the `admin_site` service registry whose `ref` is `sip:ext` or `iax:ext`. The
script finds MySQL inside the PBXware chroot (`/opt/pbxware/pw`), detects whether
the box is multi-tenant or standalone, and queries the right table(s).

- Disabled extensions (`status = 0`) **are** counted — they exist, they're just
  off.
- Archived extensions (`sip:archived_ext`) and other services that share the
  number range — ring groups, ERGs, auto attendants, conferences, AI voice
  agents, and voicemail-only leftovers from deleted extensions — are **not**
  counted.

This matters because the EAV config table (`pbxware_<code>.users`) overcounts:
it keeps orphaned rows for deleted and voicemail-only numbers. The service
registry is the trustworthy source. See [TEST_RESULTS.md](TEST_RESULTS.md) for a
worked example showing why.

## Requirements

- `sshpass` on the machine you run this from (`apt install sshpass`) — only
  needed if you use password auth; key auth needs nothing extra.
- SSH access to the PBXware server as a user that can run `mysql` (typically
  `root`).
