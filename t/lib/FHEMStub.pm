# Minimal stand-in for the parts of fhem.pl that 77_SMAEM.pm needs at
# compile time, so the module can be loaded by the test suite without FHEM.
package main;
use strict;
use warnings;
use MIME::Base64;                       # fhem.pl imports encode_base64/decode_base64 into main

use vars qw(%defs %attr %modules %selectlist %readyfnlist %data $readingFnAttributes);
$readingFnAttributes = "";
$attr{global}{modpath} = ".";
our @LOG;

sub Log3     { my ($name, $level, $text) = @_; push @LOG, [$level, $text]; return }
sub AttrVal  { my ($d, $n, $default) = @_; return $attr{$d}{$n} // $default }
sub IsDisabled { return 0 }
sub FileRead   { return (undef, ()) }   # no cache file content, no error
sub FileWrite  { return undef }

1;
