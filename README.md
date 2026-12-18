# FHEM-SMA-Speedwire

[![test](https://github.com/ktnbch/FHEM-SMA-Speedwire/actions/workflows/test.yml/badge.svg)](https://github.com/ktnbch/FHEM-SMA-Speedwire/actions/workflows/test.yml)

Development repository of the FHEM module **77_SMAEM** for SMA energy meters that send their
measurements via the "SMA Speedwire" protocol (UDP multicast).

The module is part of the official FHEM distribution and is installed with every regular
FHEM `update`. This repository is where development, pull requests and tests happen; released
versions are committed to the [FHEM SVN](https://svn.fhem.de/trac/browser/trunk/fhem/FHEM/77_SMAEM.pm).

| Module | Status |
|---|---|
| `77_SMAEM.pm` | SMA Energy Meter / Sunny Home Manager 2.0 / SMA Energy Meter CT, maintained here |
| `76_SMAInverter.pm` | SMA inverters, **maintained by MadMax / DS_Starter directly in the FHEM SVN**, see below |
| `77_SMASTP.pm` | **deprecated**, use 76_SMAInverter instead |


## 77_SMAEM

### Supported devices

| Device | Telegram | Tested with |
|---|---|---|
| SMA Energy Meter (1st generation, EMETER-10) | 600 bytes | firmware 1.02.04.R |
| SMA Energy Meter 2.0 (EMETER-20) | 600 bytes | firmware 2.00.16.R |
| Sunny Home Manager 2.0, firmware < 2.03.4.R | 600 bytes | |
| Sunny Home Manager 2.0, firmware ≥ 2.03.4.R (adds grid frequency) | 608 bytes | firmware 2.20.04.R |
| SMA Energy Meter CT (EM-3CT63A-21) | 664 bytes | firmware 2.04.00.R (since 4.4.0) |
| Elgris smart meter (SMA meter emulation) | 608 bytes | since 4.4.2, two devices with firmware 1.16.53.R / 2.11.05.R |

Telegrams of other lengths (> 600 bytes) are parsed as well; OBIS codes the module doesn't know
are listed in the reading `OBISnewItems`. Telegrams without meter readings (other devices that also
send with protocol 0x6069) are ignored; this is logged once per sender at verbose 3. Several meters on the same network are supported; each
reading is prefixed with the meter's serial number (`SMAEM<serial>_...`), and the attribute
`serialNumber` restricts a device to one or more meters.

### Requirements

- Perl module `IO::Socket::Multicast` (Debian/Raspbian: `apt-get install libio-socket-multicast-perl`)
- The FHEM host must receive the multicast group `239.12.255.254`, UDP port 9522.

As long as the FHEM host is in the same LAN segment as the meter, multicast behaves pretty much like
broadcast. Across routers, multicast forwarding has to be configured. Beware: some cheap SOHO switches
claim to support multicast but drop random multicast groups (IGMP snooping); a better switch, or a very
simple unmanaged one that treats multicast as broadcast, solves that.

`smaem_test.pl` in this repository listens for SMA-EM telegrams and prints them, without FHEM. It is
a quick way to check that the multicast data actually reaches the host.

### Define

	define <name> SMAEM [<interface>]

`<interface>` optionally selects the network interface for the multicast group, e.g. `eth0`.

Example:

	define SMA_EM SMAEM
	attr SMA_EM interval 60
	attr SMA_EM powerCost 0.28
	attr SMA_EM feedinPrice 0.08
	attr SMA_EM stateFormat {sprintf("%.1f",ReadingsVal($name,"state",0))." W"}

### Set

- `reset`: deletes and re-initializes the cache file `cacheSMAEM` (cumulative grid in/out values),
  e.g. after a meter exchange or a "Cycle discarded due to allowed diff" error state.

### Attributes

- `interval`: evaluation interval in seconds (default 60). The meters send every second; values
  below ~10 s put noticeable load on FHEM.
- `serialNumber`: serial number(s) of the meter(s) to read, separated by spaces (default: all).
- `disableSernoInReading`: omit the `SMAEM<serial>_` prefix of the readings.
- `diffAccept`: plausibility limit in kWh for the difference between two consecutive meter readings
  (default 10); larger jumps are discarded.
- `powerCost`, `feedinPrice`: price per kWh for consumption / feed-in, used for the cost readings.
- `noCoprocess`: parse in the FHEM main process instead of a forked background process.
- `timeout`: timeout of the background process in seconds (default 60).
- `disable`: disable the device.

The full documentation is the commandref in FHEM (`help SMAEM`).

### Installing a development version

Released versions come with `update`. To try a version from this repository (e.g. a pull request),
copy `77_SMAEM.pm` into the `FHEM/` directory of your installation and run `reload 77_SMAEM`. The next
`update` replaces it again with the released version.

### Tests

The OBIS parser is covered by tests that run without FHEM and on every push / pull request in
GitHub Actions:

	prove -I t/lib t/

All test telegrams are real captures:

- 1st generation Energy Meter (`em1_600.hex`)
- Energy Meter 2.0 (`em20_600.hex`, thanks to 300P)
- Energy Meter CT (`emct_664.hex`, thanks to louperti)
- two Sunny Home Manager 2.0 (`hm2_608_*.hex`, thanks to Ralli and Wzut)
- two Elgris smart meters with SMA emulation (`elgris_608_*.hex`, thanks to 300P)

Captures of other meters or firmware versions are very welcome, as a hexdump in an issue or pull request:

	tcpdump -i <interface> -c 1 -x udp port 9522 and dst 239.12.255.254

(Feel free to replace the serial number, bytes 20–23 of the UDP payload.)

### Changes

- **4.4.2** (2026-12): tolerate a wrong data length in the telegram header (Elgris smart meter), fixes a missing SoftwareVersion
- **4.4.1** (2026-12): ignore telegrams of other 0x6069 senders, fixes a PERL WARNING (line 726) seen with an Energy Meter 2.0 setup
- **4.4.0** (2026-12): support for the SMA Energy Meter CT, generic OBIS parser, tests
  (thanks to louperti, #9)
- **4.3.1** (2021-10): support for Home Manager software 2.07.5.R

The complete history is in `%SMAEM_vNotesIntern` at the top of `77_SMAEM.pm`.


## 76_SMAInverter

**76_SMAInverter.pm is no longer maintained in this repository.** It is maintained by MadMax / DS_Starter
directly in the [FHEM SVN](https://svn.fhem.de/trac/browser/trunk/fhem/FHEM/76_SMAInverter.pm) and is shipped
with every FHEM update. Support: https://forum.fhem.de/index.php/topic,56080.0.html


## 77_SMASTP

**Deprecated.** Please use 76_SMAInverter instead.


## Support

- Forum SMAEM: https://forum.fhem.de/index.php/topic,51569.0.html
- Issues and pull requests: https://github.com/ktnbch/FHEM-SMA-Speedwire, the fastest way to reach me

## Copyright

Volker Kettenbach, volker (at) kettenbach (minus) it (dot) de. Licensed under the GPL, see `LICENSE`.
