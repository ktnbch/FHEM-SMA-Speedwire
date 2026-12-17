# Stub for FHEM's Blocking.pm, used by the test suite only.
# BlockingCall records its arguments in @main::BLOCKINGCALLS.
package main;
use vars qw(@BLOCKINGCALLS);
sub BlockingCall { push @BLOCKINGCALLS, [@_]; return { pid => 4711 } }
sub BlockingKill { return undef }
1;
