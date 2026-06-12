# Test results

Validated against a live multi-tenant PBXware 8.x system. Hostname and tenant
names below are anonymized; the extension numbers, `ref` values, and counts are
the real shape of the data.

## Full run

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

## Why the registry, not the `users` table

The interesting question is whether the count is *correct*, not just plausible.
Tenant 100 reports **8**. Here are its raw service-registry rows
(`admin_site.100_pbxware`, filtered to anything ending in `ext`):

```
ext   ref                  status
100   sip:ext              1      <- counted
100   voicemail:ext        NULL
101   sip:ext              1      <- counted
101   voicemail:ext        NULL
102   voicemail:ext        NULL          (deleted ext; only voicemail debris left)
103   erg:ext              NULL          (extension ring group)
104   sip:ext              1      <- counted
104   voicemail:ext        NULL
105   sip:ext              1      <- counted
105   voicemail:ext        NULL
106   aa:ext               NULL          (auto attendant)
106   sip:archived_ext     1             (archived — not a live extension)
107   sip:ext              1      <- counted
108   sip:ext              1      <- counted
109   erg:ext              NULL
111   ai_voice_agent:ext   NULL          (AI voice agent)
112   ai_voice_agent:ext   NULL
113   sip:ext              1      <- counted
117   sip:ext              1      <- counted
200   ring_group:ext       NULL
501   conference:ext       NULL
555   erg:ext              NULL
```

Counting `ref IN ('sip:ext','iax:ext')` gives exactly **8**:
`100, 101, 104, 105, 107, 108, 113, 117`.

Now compare the EAV config table the same numbers also live in:

```
SELECT COUNT(DISTINCT ext) FROM pbxware_100.users;   -> 9
```

That returns **9** — it includes ext `102`, which has no `sip:ext` registry row
(the extension was deleted; only a voicemail mailbox remains). So the `users`
table **overcounts by including orphaned/voicemail-only numbers**, while the
service registry reflects only real extensions. The script counts the registry,
which is what the GUI and `pbxware.ext.list` API also report.
