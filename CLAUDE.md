# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

FHEM home-automation module (Perl) for the SMA Energy Meter, speaking SMA "Speedwire" (UDP port 9522). The repo is not a standalone program: `77_SMAEM.pm` is dropped into an FHEM installation's `FHEM/` directory and loaded by FHEM. The authoritative copy for FHEM users is the official FHEM SVN (`trunk/fhem/FHEM/77_SMAEM.pm`, maintainer VolkerKettenbach / SVN user `vk`); this GitHub repo is where development, PRs and tests happen. Keep changes compatible with upstream FHEM style. `$Id$` lines are SVN keywords — don't hand-edit them.

- `77_SMAEM.pm` — SMA Energy Meter (1st gen, 600-byte telegrams), Sunny Home Manager 2.0 (608 bytes with grid frequency), SMA Energy Meter CT EM-3CT63A-21 (664 bytes). Passive: joins multicast group `239.12.255.254:9522` and parses the meters' telegrams.
- `77_SMASTP.pm` — **deprecated** inverter module. Don't extend it. `76_SMAInverter.pm` is no longer in this repo; it is maintained by MadMax/DS_Starter directly in the FHEM SVN.

## Running / testing

- `prove -I t/lib t/` — test suite, runs without FHEM (also in GitHub Actions, `.github/workflows/test.yml`). Single file: `prove -v -I t/lib t/smaem_parse.t`.
- `perl -I t/lib -MFHEMStub -c 77_SMAEM.pm` — syntax check. `t/lib/` holds stubs for the parts of FHEM the module needs at compile time (`FHEMStub.pm`: `%defs`, `%attr`, `Log3`, `AttrVal`, …; `Blocking.pm`; `IO/Socket/Multicast.pm`). When the module starts using another FHEM global or function at compile time, add it there.
- All fixtures in `t/data/` are real telegrams with anonymized serials: `em1_600.hex` (1st-gen EM), `em20_600.hex` (EM 2.0, SUSyID 349, no grid frequency), `emct_664.hex` (EM CT, PR #9), `hm2_608_ralli.hex` / `hm2_608_wzut.hex` (HM 2.0 fw 2.20.04.R, FHEM forum), `elgris_608_a.hex` / `elgris_608_b.hex` (Elgris SMA emulation; `_b` announces EM 1.0 tag length 580 but sends 588 bytes of data). New captures: `tcpdump -c 1 -x udp port 9522 and dst 239.12.255.254`; the UDP payload starts at byte 28 of the IP packet, serial = payload bytes 20–23.
- `./smaem_test.pl` — standalone listener on real hardware; needs `IO::Socket::Multicast` and the same L2 segment as the meter.
- `podchecker` reports 2 errors (`=item summary` lines, missing `=encoding`) — that is FHEM's commandref convention, not a regression.

`SMA_Data_2plus.xlsx` documents the EM datagram/OBIS layout; the official spec is SMA's "EMETER-Protokoll-TI". `systemd/`, `discover.py` and `smastp_test.pl` are legacy extras.

## Architecture

Standard FHEM module contract: `SMAEM_Initialize` registers callbacks (`DefFn`, `UndefFn`, `ReadFn`, `AttrFn`, `SetFn`, `DbLog_splitFn`, …); all state lives in the device hash (`$hash->{HELPER}{...}`), readings via `readingsBulkUpdate`.

Data flow:
1. `SMAEM_Read` (FHEM select loop on the multicast socket) filters for protocol ID `6069` (hex offset 32), labels the model by telegram length and rejects telegrams < 600 bytes, extracts the meter serial (bytes 20–23), ignores telegrams without meter readings 1.8.0/2.8.0 (`SMAEM_isMeterTelegram`; other 0x6069 senders, logged once per serial at level 3), throttles per serial by `interval`. `t/smaem_read.t` tests this with a fake socket.
2. Parsing runs in a forked child via FHEM's `Blocking.pm`: `BlockingCall("SMAEM_DoParse", "name|base64data|serial|len", "SMAEM_ParseDone", ...)`. The child can't modify the parent's `$hash`, so `SMAEM_DoParse` returns a `|`-separated string to `SMAEM_ParseDone`. Attribute `noCoprocess` runs it inline. A running `$hash->{HELPER}{RUNNING_PID}` is `BlockingKill`ed before a new one.
3. `SMAEM_parseObis($hex)` is the pure, unit-tested OBIS decoder: it walks records until the end of the "SMA Net 2" tag (length at bytes 12–13, counted from byte 16) or the `00000000` end tag; if there is no end tag at the announced tag end (Elgris), the length is ignored and it reads up to the end tag. Only meter readings (D = 8) have 8-byte values; everything else has 4 bytes — momentary values (D = 4), manufacturer-specific channels (B ≥ 128, e.g. 144 = software version) and other codes such as the EM CT's error register `0:97.97.0` (D = 97 is *not* a length). The EM CT sends all D=4 values first, then the D=8 readings, plus extra channels `0:128.4.0`–`0:133.4.0`; unknown codes end up in the reading `OBISnewItems`. Keys are `"1:C.D.E"` (mapped to names in `%SMAEM_obisitem`) and `"144:0.0.0"`.
4. Multiple meters are supported; readings/internals are prefixed with `SMAEM<serial>_` (unless `disableSernoInReading`). Cumulative grid in/out sums are persisted in a cache file (`SMAEM_setCacheValue`/`SMAEM_getCacheValue`) and plausibility-checked against `diffAccept`.

## Versioning and docs inside the module

- `%SMAEM_vNotesIntern` at the top: add a new top entry (`"x.y.z" => "DD.MM.YYYY  description"`) for every behaviour change; `SMAEM_setVersionInfo` takes the highest key as module version.
- User docs are the POD commandref at the end: `=begin html` (English) and `=begin html_DE` (German) — update both — plus the `META.json` block (prereqs, repo URLs).
- Optional dependencies are loaded with `eval "use X;1" or my $XAbsent = 1;` and reported in Define instead of failing at load time.

## Release to FHEM SVN

Commits to the FHEM SVN go via `svn+ssh://vk@svn.fhem.de/trunk/fhem` (port 55522, host keys pinned in `.github/svn.fhem.de.known_hosts`). Deploy with the manual GitHub Actions workflow `svn-deploy` (repo secret `SVN_SSH_KEY`): `gh workflow run svn-deploy -f module=77_SMAEM -f change_text='...' -f expected_svn_rev=<last changed rev of 77_SMAEM.pm in SVN> -f dry_run=true`, check the diff in the run summary, then rerun with `dry_run=false`. The run aborts if the module was changed in SVN after `expected_svn_rev`. The same workflow also deploys `24_TPLinkHS110` and `24_Iluminize` from their own public repos (ktnbch/FHEM-TPLink-HS110, ktnbch/FHEM-Iluminize) using this repo's secret. Feature/bugfix commits should add an entry at the top of `fhem/CHANGED` (` - feature: 77_SMAEM: ...` / ` - bugfix:  77_SMAEM: ...`; ASCII, max. 80 chars per line, no empty lines — FHEM's update check parses it). Read-only mirror for reference: `~/GitHub/fhem-mirror` (git mirror of the SVN trunk).
