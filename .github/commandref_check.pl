#!/usr/bin/perl
# Local copy of the commandref checks of the FHEM SVN pre-commit hook
# (fhem/contrib/pre-commit): balanced tags, no tag attributes, summary <= 80
# chars, =begin/=end html, module anchor. Usage: commandref_check.pl FILE.pm
use strict;
use warnings;
use constant TAGS => qw{b code div h3 h4 i li p table td tr u ul};

my $fName = shift or die "usage: $0 FILE.pm\n";
my ($modName) = $fName =~ m,(?:^|/)\d+_(.+)\.pm$, or die "no FHEM module name: $fName\n";
my $errors = 0;
sub err { print "*** $fName: @_\n"; $errors++ }

for my $lang (qw(EN DE)) {
  my $suffix = ($lang eq "EN" ? "" : "_$lang");
  my (%tagcount, %llwct);
  $tagcount{$_} = 0 for TAGS;
  open(my $fh, '<', $fName) or die "$fName: $!\n";
  my ($skip, $line, $docCount, $hasLink, $hasSummary, $nrEnd) = (1, 0, 0, 0, 0, 0);
  while (my $l = <$fh>) {
    $line++;
    err "DOS line encoding is not supported." if ($l =~ m/^=begin html$suffix.*\r/);
    if ($l =~ m/^=item summary$suffix\s+(.+?)\s*$/) {
      err "$lang: summary is longer than 80 chars on line $line" if (length($1) > 80);
      $hasSummary = 1;
    }
    if ($l =~ m/^=begin html$suffix$/) {
      $l = <$fh>;
      err "$lang: nonempty line after =begin html." if ($l =~ m/^...*$/);
      $skip = 0; $line++; $nrEnd++;
    } elsif ($l =~ m/^=end html$suffix$/) {
      $skip = 1; $nrEnd--;
    } elsif (!$skip) {
      $docCount++;
      $hasLink = ($l =~ m/<a name="$modName"/) if (!$hasLink);
      $hasLink = ($l =~ m/<a id="$modName"/)   if (!$hasLink);
      for my $tag (TAGS) {
        my $ot = $tagcount{$tag} || 0;
        err "$lang line $line: $tag with attributes is not allowed" if ($l =~ m/<$tag ([^>]+)>/i);
        $tagcount{$tag} += () = ($l =~ /<$tag( [^>]+)?>/gi);
        $tagcount{$tag} -= () = ($l =~ /<\/$tag>/gi);
        if ($tagcount{$tag} < 0) { err "$lang: negative tagcount for $tag, line $line"; $tagcount{$tag} = 0 }
        $llwct{$tag} = $line if (!$llwct{$tag} || ($ot && !$tagcount{$tag}));
      }
    }
  }
  close($fh);
  err "$lang: No document text found"              if (!$suffix && !$docCount);
  err "$lang: No <a name=\"$modName\"> link"         if (!$suffix && $docCount && !$hasLink);
  err "$lang: No summary description found"        if (!$suffix && $docCount && !$hasSummary);
  err "$lang: =end html$suffix: " . ($nrEnd > 0 ? "missing" : "there are too many") if ($nrEnd);
  for my $tag (TAGS) {
    err "$lang: Unbalanced $tag ($tagcount{$tag}, last line ok: " . ($llwct{$tag} // 0) . ")" if ($tagcount{$tag});
  }
}
print "$fName: commandref ok\n" unless $errors;
exit($errors ? 1 : 0);
