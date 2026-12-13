#!/usr/bin/perl
# Covers found for albums with none, after each index build (item 231; ArtStore.pm sweep): a sweep asked for while one
# runs (the next build ended) is never dropped — the running one, over the old index's records, stops at its next album
# and the newest records are swept. And it goes gently (item 290): a few seconds after an album that went to the web,
# and an album no source knows rests a week, then a month, then three months.
use strict;
use warnings;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

my @asked;   # [title, cb]
BEGIN {
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
	$INC{$_} = 1 for qw(Plugins/MallardHelper/Covers.pm Plugins/MallardHelper/MusicBrainz.pm Plugins/MallardHelper/Web.pm);
}
use File::Temp ();
use Time::HiRes ();
my (@timers, $dir);
{ no warnings qw(redefine once);
	*Slim::Utils::Timers::setTimer = sub { push @timers, { at => $_[1], code => $_[2] } };
	*Slim::Utils::Timers::killTimers = sub { my $c = $_[1]; @timers = grep { $_->{code} != $c } @timers };
	*Slim::Utils::Prefs::dir = sub { $dir };
	*Plugins::MallardHelper::Covers::albumKeyOf = sub { lc "$_[0]|$_[1]" };
}
require Plugins::MallardHelper::ArtStore;
my $realResolve = \&Plugins::MallardHelper::ArtStore::resolve;
{ no warnings qw(redefine once); *Plugins::MallardHelper::ArtStore::resolve = sub { push @asked, [ $_[0], $_[3] ] } }
sub answer { my $a = shift @asked; $a->[1]->(@_) }
my $sweep = \&Plugins::MallardHelper::ArtStore::sweep;

my @old = map { { title => "Old $_", subtitle => 'X' } } 1 .. 3;
my @new = map { { title => "New $_", subtitle => 'X' } } 1 .. 2;
$sweep->(\@old);
ok('the first sweep asks for its first album', @asked == 1 && $asked[0][0] eq 'Old 1');
$sweep->(\@new);                     # the next build ended meanwhile
ok('a second sweep while it runs: nothing asked at once', @asked == 1);
answer('k1');
ok('the old sweep stops at its next album; the newest records are swept', @asked == 1 && $asked[0][0] eq 'New 1');
answer(undef);
ok('…on to their next', @asked == 1 && $asked[0][0] eq 'New 2');
answer('k2');
ok('…and done, the cover kept on the newest record', !@asked && ($new[1]{image_key} // '') eq 'k2');
$sweep->(\@new);
ok('a sweep later: only what still has none', @asked == 1 && $asked[0][0] eq 'New 1');


# ---- gently (item 290) ----
my @three = map { { title => "Gap $_", subtitle => 'X' } } 1 .. 3;
answer("k") while @asked;   # the sweep before, finished
@timers = ();
$sweep->(\@three);
ok('a new sweep asks for its first album', @asked == 1 && $asked[0][0] eq 'Gap 1');
answer(undef, 1);    # looked for on the web, none found
ok('after an album that went to the web, the next is not asked at once', @asked == 0);
ok('…but a few seconds on', @timers == 1 && $timers[0]{at} - Time::HiRes::time() > 2 && $timers[0]{at} - Time::HiRes::time() <= 3.1);
(shift @timers)->{code}->();
ok('…and then it is', @asked == 1 && $asked[0][0] eq 'Gap 2');
answer();            # kept, or a miss still resting: the web not asked
ok('an album that did not go to the web: straight on to the next', @asked == 1 && $asked[0][0] eq 'Gap 3' && !@timers);
answer('k3', 1);
ok('the last one found, kept on its record', !@asked && $three[2]{image_key} eq 'k3' && @timers == 1);
(shift @timers)->{code}->();
$sweep->([ { title => 'After', subtitle => 'X' } ]);
ok('…and the sweep over at its next turn: a new one starts at once', @asked == 1 && $asked[0][0] eq 'After' && !@timers);
answer();

# a miss rests longer each time: a week, a month, three months
my $rest = \&Plugins::MallardHelper::ArtStore::rest;
my $day = 24 * 60 * 60;
ok('rests: 7, 30, 90, 90 days', join(',', map { int($rest->($_) / $day + 0.5) } 1 .. 4) eq '7,30,90,90');
$dir = File::Temp::tempdir(CLEANUP => 1);
my $looked = 0;
{ no warnings qw(redefine once); *Plugins::MallardHelper::ApiCovers::producers = sub { ($looked++, sub { $_[0]->([]) })[1] } }
my $got;
my $ask = sub { $got = undef; $realResolve->('Live 1999', 'Band', undef, sub { $got = [@_] }); $got };
my $idx = sub { Plugins::MallardHelper::ArtStore::_load() };
my $ago = sub { $idx->()->{misses}{'live 1999|band'} = int((Time::HiRes::time() - $_[0] * $day) * 1000) };
$ask->();
ok('the first look goes to the web, finds none: a miss, counted once', $looked == 1 && $got->[1] && !defined $got->[0] && $idx->()->{missN}{'live 1999|band'} == 1);
$ask->();
ok('asked again at once: resting, the web not asked', $looked == 1 && !$got->[1]);
$ago->(8); $ask->();
ok('a week on: looked for again, the second miss', $looked == 2 && $got->[1] && $idx->()->{missN}{'live 1999|band'} == 2);
$ago->(8); $ask->();
ok('a week after the second: still resting (a month now)', $looked == 2 && !$got->[1]);
$ago->(31); $ask->();
ok('a month on: looked for, the third', $looked == 3 && $idx->()->{missN}{'live 1999|band'} == 3);
$ago->(31); $ask->();
ok('a month after the third: resting (three months now)', $looked == 3);
$ago->(91); $ask->();
ok('three months on: looked for again', $looked == 4);
delete $idx->()->{missN}{'live 1999|band'}; $ago->(8); $ask->();
ok('a miss kept by an older index (no count): a week, then counted as the second', $looked == 5 && $idx->()->{missN}{'live 1999|band'} == 2);
Plugins::MallardHelper::ArtStore::forget();
ok('the counts are kept with the index', $idx->()->{missN}{'live 1999|band'} == 2);

print "\n$pass/" . ($pass + $fail) . " artwork sweep tests passed.\n";
exit($fail ? 1 : 0);
