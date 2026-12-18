#!/usr/bin/perl
# Tests for SMAEM_parseObis (77_SMAEM.pm) without a running FHEM.
#
#   prove -I t/lib t/
#
# Real captures (serial numbers anonymized):
#   t/data/em1_600.hex   SMA Energy Meter, 1st gen, firmware 1.02.04.R
#   t/data/emct_664.hex  SMA Energy Meter CT (EM-3CT63A-21), firmware 2.04.00.R,
#                        provided by louperti in PR #9
#   t/data/hm2_608_ralli.hex, t/data/hm2_608_wzut.hex
#                        Sunny Home Manager 2.0, firmware 2.20.04.R, posted by
#                        Ralli and Wzut in the FHEM forum (topic 51569)
#   t/data/elgris_608_a.hex, t/data/elgris_608_b.hex
#                        Elgris smart meters emulating an SMA meter, posted by
#                        300P in the FHEM forum (msg1373278). elgris_608_b
#                        announces the tag length of an EM 1.0 (580) but sends
#                        8 bytes more (grid frequency).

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
# Sunny Home Manager 2.0 >= 2.03.4.R: 608 bytes, momentary value and meter
# reading of each channel alternate, plus the grid frequency 1:14.4.0 (0.001 Hz)
my $freq = "000e0400" . sprintf("%08x", 50012);          # used by later tests
my $hm2  = fixture("hm2_608_ralli.hex");

my %hm2_expected = (
    "hm2_608_ralli.hex" => { "1:1.4.0" => 105722, "1:1.8.0" => 45967455720,  "1:2.8.0" => 154314086760, "1:14.4.0" => 50000, "1:32.4.0" => 221727 },
    "hm2_608_wzut.hex"  => { "1:1.4.0" => 22474,  "1:1.8.0" => 119271461760, "1:2.8.0" => 159785877600, "1:14.4.0" => 49975, "1:32.4.0" => 233499 },
);

for my $file (sort keys %hm2_expected) {
    subtest "HM 2.0, 608 bytes (real capture $file)" => sub {
        my $hex = fixture($file);
        is(length($hex)/2, 608, "608 bytes");
        my ($obis, $warn) = SMAEM_parseObis($hex);
        ok(!defined $warn, "no parse warning") or diag $warn;
        is(scalar(keys %$obis), 60, "59 measured values + software version");
        is($obis->{$_}, $hm2_expected{$file}{$_}, $_) for sort keys %{$hm2_expected{$file}};
        is($obis->{"144:0.0.0"}, "2.20.04.R", "software version");
    };
}

# ---------------------------------------------------------------------------
# EM CT, 664 bytes (real capture from PR #9). Differences to the EM1:
# all momentary values (D=4) first, then the meter readings (D=8), extra
# channels 0:128.4.0 - 0:133.4.0, and after the software version the error
# register 0:97.97.0 - its D byte (97) is not a length, the value has 4 bytes.
my $ct = fixture("emct_664.hex");

subtest "EM CT, 664 bytes (real capture)" => sub {
    is(length($ct)/2, 664, "664 bytes");
    my ($obis, $warn) = SMAEM_parseObis($ct);
    ok(!defined $warn, "no parse warning") or diag $warn;
    is(scalar(keys %$obis), 67, "66 records + software version");
    is($obis->{"1:1.4.0"},   3064,        "SUM Wirkleistung Bezug (0.1 W)");
    is($obis->{"1:1.8.0"},   423951480,   "SUM Wirkleistung Bezug Zaehler (Ws)");
    is($obis->{"1:2.8.0"},   229175640,   "SUM Wirkleistung Einspeisung Zaehler");
    is($obis->{"1:13.4.0"},  525,         "SUM Leistungsfaktor");
    is($obis->{"1:14.4.0"},  49955,       "grid frequency");
    is($obis->{"1:32.4.0"},  238817,      "L1 Spannung (mV)");
    is($obis->{"1:70.8.0"},  146386080,   "last meter reading");
    is($obis->{"1:128.4.0"}, 414242,      "extra channel 0:128.4.0");
    is($obis->{"144:0.0.0"}, "2.04.00.R", "software version");
    is($obis->{"1:97.97.0"}, 0,           "error register behind the software version");

    my @used = do { open(my $fh, '<', "$FindBin::Bin/../77_SMAEM.pm") or die $!; local $/; my $src = <$fh>; $src =~ /\$obis->\{"(1:[\d.]+)"\}/g };
    my %used = map { $_ => 1 } @used;
    is_deeply([ grep { !exists $obis->{$_} } sort keys %used ], [], "every OBIS value used by SMAEM_DoParse is present");
};

# ---------------------------------------------------------------------------
# Manufacturer specific records (B >= 128) carry 4-byte values whatever D says
subtest "Elgris smart meters, 608 bytes (real captures)" => sub {
    my %exp = (
        "elgris_608_a.hex" => "1.16.53.R",
        "elgris_608_b.hex" => "2.11.05.R",
    );
    for my $f (sort keys %exp) {
        my $hex = fixture($f);
        my ($obis, $warn) = SMAEM_parseObis($hex);
        ok(!defined $warn, "$f: no parse warning") or diag $warn;
        is(scalar(keys %$obis), 60, "$f: 59 values + software version");
        is($obis->{"144:0.0.0"}, $exp{$f}, "$f: software version");
        ok(defined $obis->{"1:73.4.0"}, "$f: last L3 value present");
    }
    my $b = fixture("elgris_608_b.hex");
    is(16 + hex(substr($b,24,4)), 596, "elgris_608_b: header claims the SMA Net 2 tag ends at byte 596");
    is(substr($b, 596*2, 8), "90000000", "elgris_608_b: ... but the software version record starts there");
};

# ---------------------------------------------------------------------------
subtest "manufacturer specific records after the software version" => sub {
    my $vendor = join "", map { sprintf("%02x%02x%02x%02x%08x", 0x91 + $_, 200, 0xff, $_, 0xdeadbeef) } 0..6;
    my $x = insert_record($hm2, 604, $vendor);             # behind the software version (596 in HM2)
    my ($obis, $warn) = SMAEM_parseObis($x);
    ok(!defined $warn, "no parse warning") or diag $warn;
    is($obis->{"144:0.0.0"}, "2.20.04.R", "software version");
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
