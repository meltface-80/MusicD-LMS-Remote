#!/usr/bin/perl
# A pause or play the phone never heard (owner, 14 Dec, item 310; PhonePlay.pm, Phones.pm): Wi-Fi off, Lyrion still holds
# the phone's old event channel open and nothing tells it the phone has gone; a Play pressed before the phone's new channel
# (over Tailscale) opens went down the dead one, and the phone stayed paused. The last pause or resume is kept and told
# again when a channel opens, unless the phone has said it acted on it; two minutes at most; a stop or a new track ends it.
# A phone heard from in the last minute is only down for a moment: Lyrion resumes it in place.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

BEGIN {
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
require Plugins::MallardHelper::PhonePlay;
my $P = 'Plugins::MallardHelper::PhonePlay';
my ($sent, $heard, $again, $brief) = map { $P->can($_) } qw(sent heard again brief);

# the owner's sequence: playing on Wi-Fi, paused (the phone acted on it), Wi-Fi off, Play pressed, the new channel opens
my $s = $sent->(undef, { cmd => 'pause' }, 100);
ok('a pause sent: kept', $s && $s->{cmd} eq 'pause');
$s = $heard->($s, { ev => 'pos', seq => 3, ms => 9000, playing => 0 });
ok('the phone reported paused: acted on, never told again', !defined $s && !$again->($s, 101));
$s = $sent->($s, { cmd => 'resume' }, 200);   # down the dead channel
ok('Play pressed while the phone changes networks: the resume kept', $s && $s->{cmd} eq 'resume');
$s = $heard->($s, { ev => 'pos', seq => 3, ms => 9000, playing => 0 });
ok('a report that it is still paused (over the new network, before its channel): still owed', $s && $s->{cmd} eq 'resume');
my $e = $again->($s, 205);
ok('the new channel opens: told resume again', $e && $e->{cmd} eq 'resume');
$s = $heard->($s, { ev => 'pos', seq => 3, ms => 9000, playing => 1 });
ok('it reports playing: done, never told again', !defined $s && !$again->($s, 206));

# what ends it, and what leaves it alone
$s = $sent->(undef, { cmd => 'resume' }, 300);
ok('a track starting counts as playing', !defined $heard->($s, { ev => 'started', seq => 4, playing => 1 }));
ok('a stop replaces it', !defined $sent->($s, { cmd => 'stop' }, 301));
ok('a new track (a fresh add) replaces it', !defined $sent->($s, { cmd => 'add', seq => 5, fresh => 1 }, 301));
ok('the next track queued leaves it', $sent->($s, { cmd => 'add', seq => 5, fresh => 0 }, 301) == $s);
ok('…as Relay sends them: fresh \1 replaces it, fresh \0 (a reference, always true to Perl) leaves it',
	!defined $sent->($s, { cmd => 'add', seq => 5, fresh => \1 }, 301) && $sent->($s, { cmd => 'add', seq => 5, fresh => \0 }, 301) == $s);
ok('a track dropped leaves it', $sent->($s, { cmd => 'drop', seq => 5 }, 301) == $s);
ok('a volume or a limit leaves it', $sent->($s, { cmd => 'volume', value => 20 }, 301) == $s && $sent->($s, { cmd => 'limit', max => 100 }, 301) == $s);
my $p = $sent->($s, { cmd => 'pause' }, 302);
ok('a pause after a resume: the pause is what is owed', $p->{cmd} eq 'pause' && $again->($p, 303)->{cmd} eq 'pause');
ok('a report of playing doesn\'t settle a pause', $heard->($p, { ev => 'pos', seq => 3, playing => 1 }) == $p);
ok('a report of no ev settles nothing', $heard->($p, { playing => 0 }) == $p);

# two minutes
ok('within two minutes: told again', $again->($s, 300 + 119));
ok('after two minutes: dropped', !$again->($s, 300 + 121));

# down for a moment: heard from in the last minute
ok('heard from 30 s ago: down for a moment (resumed in place)', $brief->(1000, 1030));
ok('heard from over a minute ago: not (Lyrion restarts the track at its place, as before)', !$brief->(1000, 1061));
ok('never heard from: not', !$brief->(0, 1030) && !$brief->(undef, 1030));

# Phones.pm uses all of it
open(my $fh, '<', "$FindBin::Bin/../MallardHelper/Phones.pm") or die; my $src = do { local $/; <$fh> };
ok("Phones.pm keeps what it tells the phone (_tell → sent)", $src =~ /sub _tell \{.*?PhonePlay::sent.*?\n\}/s);
ok('…settles it on the phone\'s report (report → heard)', $src =~ /sub report \{.*?PhonePlay::heard.*?\n\}/s);
ok('…tells it again on a channel opening (events → again)', $src =~ /sub events \{.*?PhonePlay::again.*?\n\}/s);
ok('…and resumes in place while the phone is down for a moment (resumesInPlace → brief)', $src =~ /sub resumesInPlace \{[^\n]*PhonePlay::brief/);

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
