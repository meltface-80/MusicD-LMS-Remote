#!/usr/bin/perl
# Albums and Appearances by Lyrion's roles (item 293; Browse.pm lyrionRole, the rule of Lyrion's own
# Slim/Menu/BrowseLibrary/Releases.pm): an album artist's album is theirs; an artist's (or track artist's) too when no one
# else is its album artist; anything else, and a compilation they aren't album artist of, is an Appearance.
use strict;
use warnings;
use FindBin;
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }
use Plugins::MallardHelper::Browse;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
my $role = \&Plugins::MallardHelper::Browse::lyrionRole;

# The user's "Metheny / Mehldau": album artists Pat Metheny and Brad Mehldau, Larry Grenadier an artist on two tracks
ok('Brad Mehldau, an album artist: his album', $role->('5,1', 0, 1) == 1);
ok('Pat Metheny, an album artist: his album', $role->('1,5', 0, 1) == 1);
ok('Larry Grenadier, a track artist with album artists: an Appearance', $role->('6', 0, 1) == 0);
ok('an artist with album artists of its own: an Appearance', $role->('1', 0, 1) == 0);
ok('an artist and no album artist: theirs', $role->('1', 0, 0) == 1);
ok('a track artist and no album artist: theirs (Lyrion\'s /ARTIST/)', $role->('6', 0, 0) == 1);
ok('a composer only: an Appearance', $role->('2', 0, 0) == 0);
ok('a band, a conductor: Appearances', $role->('4', 0, 0) == 0 && $role->('3', 0, 0) == 0);
ok('a compilation they sing on: an Appearance', $role->('1', 1, 0) == 0);
ok('a compilation they are album artist of: theirs', $role->('5', 1, 0) == 1);
ok('no roles said: an Appearance', $role->(undef, 0, 0) == 0 && $role->('', 0, 0) == 0);

print "$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
