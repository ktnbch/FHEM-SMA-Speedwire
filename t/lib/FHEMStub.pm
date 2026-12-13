# Minimal stand-in for the parts of fhem.pl that 77_SMAEM.pm needs at
# compile time, so the module can be loaded by the test suite without FHEM.
package main;
use strict;
use warnings;

use vars qw(%defs %attr %modules %selectlist %readyfnlist %data $readingFnAttributes);
$readingFnAttributes = "";
our @LOG;

sub Log3     { my ($name, $level, $text) = @_; push @LOG, [$level, $text]; return }
sub AttrVal  { my ($d, $n, $default) = @_; return $attr{$d}{$n} // $default }
sub IsDisabled { return 0 }

1;
