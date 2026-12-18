#!/usr/bin/perl
# Tests for SMAEM_Read (77_SMAEM.pm) with a fake multicast socket:
# which telegrams are handed to the background parser and which are ignored.
#
#   prove -I t/lib t/
#
# t/data/em20_600.hex: SMA Energy Meter 2.0 (SUSyID 349, firmware 2.00.16.R),
# posted by 300P in the FHEM forum (topic 51569, msg1373211), serial anonymized.

use strict;
use warnings;
use FindBin;
use lib "$FindBin::Bin/lib";
use Test::More;

use FHEMStub;
use Blocking;
require "$FindBin::Bin/../77_SMAEM.pm";

sub fixture {
    my $file = "$FindBin::Bin/data/$_[0]";
    open(my $fh, '<', $file) or die "$file: $!";
    my $hex = <$fh>;
    close($fh);
    chomp $hex;
    return $hex;
}

{
    package FakeSocket;
    sub new  { my ($c, $data) = @_; return bless { data => $data }, $c }
    sub recv { $_[1] = $_[0]{data}; return '' }
}

sub new_device {
    my $hash = { NAME => "em", TYPE => "SMAEM", INTERVAL => 60, HELPER => { STARTTIME => time() - 3600, FAULTEDCYCLES => 0 } };
    $main::defs{em} = $hash;
    return $hash;
}

sub read_telegram {
    my ($hash, $hex) = @_;
    $hash->{TCPDev} = FakeSocket->new(pack('H*', $hex));
    @main::BLOCKINGCALLS = ();
    @main::LOG = ();
    SMAEM_Read($hash);
    return scalar @main::BLOCKINGCALLS;
}

# ---------------------------------------------------------------------------
subtest "EM 2.0, 600 bytes (real capture)" => sub {
    my ($obis, $warn) = SMAEM_parseObis(fixture("em20_600.hex"));
    ok(!defined $warn, "no parse warning") or diag $warn;
    is(scalar(keys %$obis), 59, "58 measured values + software version");
    is($obis->{"144:0.0.0"}, "2.00.16.R", "software version");
    is($obis->{"1:1.4.0"}, 12692, "SUM Wirkleistung Bezug (0.1 W)");
    ok(!exists $obis->{"1:14.4.0"}, "no grid frequency");
};

# ---------------------------------------------------------------------------
subtest "telegrams of all known meters are parsed" => sub {
    for my $f (qw(em1_600.hex em20_600.hex hm2_608_ralli.hex hm2_608_wzut.hex emct_664.hex elgris_608_a.hex elgris_608_b.hex)) {
        my $hash = new_device();
        is(read_telegram($hash, fixture($f)), 1, "$f handed to the background parser");
        ok(SMAEM_isMeterTelegram((SMAEM_parseObis(fixture($f)))[0]), "$f is a meter telegram");
    }
};

# ---------------------------------------------------------------------------
# Another device sending protocol 0x6069 without meter readings, e.g. only
# momentary values: build it from the EM1 telegram, cut after 1:1.4.0 and
# give it a longer length than any meter so it isn't rejected by length.
subtest "0x6069 telegram without meter readings is ignored" => sub {
    my $em1     = fixture("em1_600.hex");
    my $foreign = substr($em1, 0, 2*36) . ("0003" . "0400" . "00000000") x 71 . "00000000";
    substr($foreign, 24, 4) = sprintf("%04x", length($foreign)/2 - 16 - 4);
    substr($foreign, 40, 8) = sprintf("%08x", 1234567890);
    ok(length($foreign)/2 > 600, "longer than 600 bytes (" . length($foreign)/2 . ")");
    ok(!SMAEM_isMeterTelegram((SMAEM_parseObis($foreign))[0]), "not a meter telegram");

    my $hash = new_device();
    is(read_telegram($hash, $foreign), 0, "not handed to the background parser");
    my @l3 = grep { $_->[0] == 3 && $_->[1] =~ /serial 1234567890 .*no meter readings, ignored/ } @main::LOG;
    is(scalar(@l3), 1, "logged once at level 3");
    ok(!exists $hash->{MODEL}, "MODEL not changed");

    read_telegram($hash, $foreign);
    ok(!grep({ $_->[0] <= 3 } @main::LOG), "second time not at level 3 any more");

    is(read_telegram($hash, fixture("em1_600.hex")), 1, "real meter on the same device is still parsed");
};

done_testing();
