# pbx-ext-count

> **Replaced by `dt extensions`.** The D&T team's `dt` tool (`bernis/dt` on our Gitea) counts
> the same way and adds disabled and archived columns, the licence limit, `--list`, and a CSV
> that keeps tenant names from running as spreadsheet formulas. On a box with `dt` in PATH:
> `ssh -p 2020 root@HOST dt ext --csv > HOST.csv`. This script is no longer updated.

Count the extensions on a [PBXware](https://www.bicomsystems.com/products/pbxware)
server over SSH — one number on standalone, a per-tenant breakdown on multi-tenant.

## Usage

```bash
./ext-count.sh                # prompts for host, user (root), port (22)
./ext-count.sh 1.2.3.4        # host as argument, prompts for the rest
./ext-count.sh --csv 1.2.3.4  # same, and also save the result as CSV
```

Authentication is left entirely to `ssh` — your key if you have one on the box,
otherwise `ssh` asks for the password itself. The script never reads, stores or
forwards a password, so there is nothing to leak and nothing extra to install.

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

**CSV** — add `--csv` and the same result is also saved to
`ext-count_<host>_<timestamp>.csv` in the current directory, ready to sort and
filter in Google Sheets. Names are quoted, so commas in them are safe, and there
is no TOTAL row to get in the way of sorting (sum the column instead):

```
tenant,name,extensions
100,"Acme Corp",8
101,"Beta Industries",3
102,"Internal",2
103,"Lab Tenant",0
999,"QA Sandbox",2
```

On standalone the file is just the `extensions` header and the one count.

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

- `bash` and `ssh` on the machine you run this from. Nothing else — no
  `sshpass`, no other packages.
- SSH access to the PBXware server as a user that can run `mysql` (typically
  `root`).
