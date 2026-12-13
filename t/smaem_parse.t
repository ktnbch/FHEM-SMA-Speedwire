#!/usr/bin/perl
# Tests for SMAEM_parseObis (77_SMAEM.pm) without a running FHEM.
#
#   prove -I t/lib t/
#
# t/data/em1_600.hex is a real telegram of an SMA Energy Meter (1st gen,
# firmware 1.02.04.R), captured 2026-12-13, serial number anonymized.
# The HM 2.0 and EM CT telegrams below are SYNTHETIC: they are derived from
# the real one following the SMA meter protocol spec and the known packet
# lengths (608 / 664 bytes). Replace them by real captures once available.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;

use FHEMStub;
require "$FindBin::Bin/../77_SMAEM.pm";

sub fixture {
    my $file = "$FindBin::Bin/data/$_[0]";
    open(my $fh, '<', $file) or die "$file: $!";
    my $hex = <$fh>;
    close($fh);
    chomp $hex;
    return $hex;
}

# Insert raw record hex at a byte offset and grow the SMA Net 2 tag length
sub insert_record {
    my ($hex, $byte, $rec) = @_;
    substr($hex, $byte*2, 0) = $rec;
    my $taglen = hex(substr($hex,24,4)) + length($rec)/2;
    substr($hex, 24, 4) = sprintf("%04x", $taglen);
    return $hex;
}

my $em1 = fixture("em1_600.hex");
is(length($em1)/2, 600, "EM1 fixture has 600 bytes");

# ---------------------------------------------------------------------------
subtest "EM 1st generation, 600 bytes (real capture)" => sub {
    my ($obis, $warn) = SMAEM_parseObis($em1);
    ok(!defined $warn, "no parse warning") or diag $warn;
    is(scalar(keys %$obis), 59, "58 measured values + software version");
    is($obis->{"1:1.4.0"},  23622,        "SUM Wirkleistung Bezug (0.1 W)");
    is($obis->{"1:1.8.0"},  419879993040, "SUM Wirkleistung Bezug Zaehler (Ws)");
    is($obis->{"1:2.4.0"},  0,            "SUM Wirkleistung Einspeisung");
    is($obis->{"1:2.8.0"},  308300603040, "SUM Wirkleistung Einspeisung Zaehler");
    is($obis->{"1:13.4.0"}, 999,          "SUM Leistungsfaktor");
    is($obis->{"1:32.4.0"}, 230285,       "L1 Spannung (mV)");
    is($obis->{"1:73.4.0"}, 997,          "L3 Leistungsfaktor (last record)");
    is($obis->{"144:0.0.0"}, "1.02.04.R", "software version");
    ok(!exists $obis->{"1:14.4.0"}, "EM1 sends no grid frequency");
};

# ---------------------------------------------------------------------------
# HM 2.0 >= 2.03.4.R: 8 bytes more = grid frequency 1:14.4.0 (0.001 Hz)
my $freq = "000e0400" . sprintf("%08x", 50012);
my $hm2  = insert_record($em1, 156, $freq);              # after 1:13.4.0

subtest "HM 2.0, 608 bytes (synthetic)" => sub {
    is(length($hm2)/2, 608, "608 bytes");
    my ($obis, $warn) = SMAEM_parseObis($hm2);
    ok(!defined $warn, "no parse warning") or diag $warn;
    is($obis->{"1:14.4.0"}, 50012, "grid frequency");
    is($obis->{"1:1.8.0"}, 419879993040, "values behind the new record unchanged");
    is($obis->{"144:0.0.0"}, "1.02.04.R", "software version");
};

# ---------------------------------------------------------------------------
# EM CT, 664 bytes: hypothesis for the parse warnings reported in PR #9 -
# 56 more bytes after the software version record, made of manufacturer
# specific records (B >= 128) whose D byte is NOT a length. The spec says
# manufacturer specific values are always 4 bytes.
my $fwpos = 596;                                          # software version record in $hm2 (588 in EM1 + 8)
is(substr($hm2, $fwpos*2, 2), "90", "software version record found in HM2 telegram");
my $vendor = join "", map { sprintf("%02x%02x%02x%02x%08x", 0x91 + $_, 200, 0xff, $_, 0xdeadbeef) } 0..6;
my $ct = insert_record($hm2, $fwpos + 8, $vendor);

subtest "EM CT, 664 bytes (synthetic, vendor records after software version)" => sub {
    is(length($ct)/2, 664, "664 bytes");
    my ($obis, $warn) = SMAEM_parseObis($ct);
    ok(!defined $warn, "no parse warning") or diag $warn;
    is($obis->{"1:1.4.0"}, 23622, "measured values parsed");
    is($obis->{"1:14.4.0"}, 50012, "grid frequency parsed");
    is($obis->{"144:0.0.0"}, "1.02.04.R", "software version");
    is(scalar(grep { !/^1:|^144:/ } keys %$obis), 0, "vendor records are skipped, no garbage keys");
};

# ---------------------------------------------------------------------------
subtest "standard record after software version is not lost" => sub {
    my $late = insert_record($em1, 596, $freq);           # 1:14.4.0 behind the software version
    my ($obis, $warn) = SMAEM_parseObis($late);
    ok(!defined $warn, "no parse warning") or diag $warn;
    is($obis->{"1:14.4.0"}, 50012, "grid frequency behind software version parsed");
};

# ---------------------------------------------------------------------------
subtest "data behind the SMA Net 2 tag is ignored" => sub {
    my $trailer = $em1 . "00010400" . sprintf("%08x", 4711);  # junk after the end tag
    my ($obis) = SMAEM_parseObis($trailer);
    is($obis->{"1:1.4.0"}, 23622, "value from inside the tag");
    is(scalar(keys %$obis), 59, "nothing parsed from behind the tag");
};

# ---------------------------------------------------------------------------
subtest "truncated telegram" => sub {
    my $cut = substr($em1, 0, 40*2 + 4);                   # cut in the middle of 1:1.8.0
    my ($obis, $warn) = SMAEM_parseObis($cut);
    like($warn, qr/truncated OBIS record 0:1\.8\.0/, "warning names the truncated record");
    is($obis->{"1:1.4.0"}, 23622, "values before the cut are kept");
    ok(!exists $obis->{"1:1.8.0"}, "truncated value is not stored");

    my ($empty, $w2) = SMAEM_parseObis("534d4100");
    like($w2, qr/too short/, "too short telegram");
    is(scalar(keys %$empty), 0, "no values");
};

done_testing();
