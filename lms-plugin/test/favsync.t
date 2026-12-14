#!/usr/bin/perl
# Favourites both ways (item 303; FavSync.pm, ApiFavourites.pm): an album added to Lyrion's Favorites (Material, Lyrion's
# pages, a remote) becomes a Mallard favourite, one taken out leaves Mallard's — beside a baseline written with the
# entries, so nothing is taken out on a first look or a guess, Mallard's own changes don't come back as Lyrion's, and a
# heart tapped meanwhile makes the pass's write a conflict that is compared again.
use strict;
use warnings;
use utf8;
use FindBin;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

BEGIN {
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
	$INC{$_} = 1 for map { "Plugins/MallardHelper/$_.pm" } qw(Index Store Ask);
}

# ---- Lyrion, stood in -------------------------------------------------------------------------------------------
our (@favs, @asked, @timers, %store, $mirrored, $nested, @subs, @deletes);
package Opml { sub new { bless {}, shift } sub all { [ map { +{ %$_ } } @main::favs ] } }
package Req { sub isStatusError { 0 } }
package main;
{ no warnings qw(once redefine);
	*Slim::Plugin::Favorites::OpmlFavorites::new = sub { Opml->new };
	*Slim::Control::Request::subscribe = sub { push @subs, $_[1] };
	*Slim::Control::Request::executeRequest = sub {
		my $w = $_[1];
		push @asked, join ' ', @$w;
		if ($w->[0] eq 'favorites' && $w->[1] eq 'delete') {   # Lyrion's: one entry a delete, by its exact text
			(my $u = $w->[2]) =~ s/^url://;
			my ($i) = grep { $favs[$_]{url} eq $u } reverse 0 .. $#favs;
			splice @favs, $i, 1 if defined $i;
			push @deletes, $u;
		}
		if ($w->[0] eq 'favorites' && $w->[1] eq 'add') { my %p = map { /^(\w+):(.*)$/s ? ($1 => $2) : () } @$w[2 .. $#$w]; push @favs, { url => $p{url}, title => $p{title} } }
		return bless {}, 'Req';
	};
	*Slim::Utils::Timers::setTimer = sub { push @timers, { at => $_[1], code => $_[2] } };
	*Slim::Utils::Timers::killTimers = sub { my $code = $_[1]; @timers = grep { $_->{code} != $code } @timers };
}
require Plugins::MallardHelper::FavSync;
require Plugins::MallardHelper::ApiFavourites;
my $F = 'Plugins::MallardHelper::FavSync';
my $ix;
{ no warnings qw(once redefine);
	*Plugins::MallardHelper::Store::doc = sub { my $s = $store{ $_[0] } or return (undef, 0); (JSON::PP::decode_json(JSON::PP::encode_json($s->[1])), $s->[0]) };
	*Plugins::MallardHelper::Store::put = sub { my ($n, $v, $rev) = @_; my $s = $store{$n} || [0]; return undef if $s->[0] != $rev; $store{$n} = [$s->[0] + 1, $v]; $s->[0] + 1 };
	*Plugins::MallardHelper::Store::mirrored = sub { $mirrored };
	*Plugins::MallardHelper::Index::ready = sub { $_[0]->($ix) };
	*Plugins::MallardHelper::Nested::nested = sub { $nested };
}
require JSON::PP;
sub fire { my @t = @timers; @timers = (); $_->{code}->() for @t }
sub doc { $store{favourites} ? $store{favourites}[1] : {} }
sub keys_ { join ',', sort map { $_->{key} } @{ doc()->{entries} || [] } }

# ---- the addresses ------------------------------------------------------------------------------------------------
ok('a streaming album\'s address: its service and id (wimp is TIDAL)', join(',', $F->can('streamOf')->('qobuz:album:0060254')) eq 'qobuz,0060254'
	&& join(',', $F->can('streamOf')->('tidal://album:123')) eq 'tidal,123' && join(',', $F->can('streamOf')->('wimp:album:9')) eq 'tidal,9');
ok('a track or a station is no album', !$F->can('streamOf')->('qobuz://12345.flac') && !$F->can('streamOf')->('http://radio/x'));
my @db = $F->can('dbOf')->('db:album.title=Bj%C3%B6rk%20%26%20Co&contributor.name=A%2FB');
ok('Lyrion\'s db: address read back to its names', "@db" eq 'Björk & Co A/B');
ok('only that exact shape', !$F->can('dbOf')->('db:album.title=X&contributor.name=Y&work.title=Z'));

# ---- which album ------------------------------------------------------------------------------------------------
my @recs = (
	{ offset => 0, title => 'Homogenic', subtitle => 'Björk', nTitle => 'homogenic', nArtist => 'bjork', favUrl => 'db:album.title=Homogenic&contributor.name=Bj%C3%B6rk', image_key => 'aa11bb22' },
	{ offset => 1, title => 'Kid A', subtitle => 'Radiohead', nTitle => 'kid a', nArtist => 'radiohead', extid => 'qobuz:album:777', source => 'qobuz' },
);
$ix = { records => \@recs, byOffset => { map { ($_->{offset} => $_) } @recs } };
my $of = sub { $F->can('albumOf')->($ix, shift) };
ok('a library album by its favorites_url, decoded', ($of->('db:album.title=Homogenic&contributor.name=Bj%c3%b6rk') || {})->{image_key} eq 'aa11bb22');
ok('an imported Qobuz album by its extid, whichever form the address takes', ($of->('qobuz://album:777') || {})->{title} eq 'Kid A' && ($of->('qobuz:album:777') || {})->{qobuz_id} eq '777');
my $named = $of->('db:album.title=Blue&contributor.name=Joni%20Mitchell');
ok('a db: album the library lacks: by its names', ref $named && $named->{title} eq 'Blue' && $named->{artist} eq 'Joni Mitchell');
ok('a track is not an album', $of->('file:///music/a.flac') eq '');
ok('a streaming album not yet named: undef (waits)', !defined $of->('tidal://album:55'));

# ---- the comparison -------------------------------------------------------------------------------------------------
my $rec = sub { my ($k, $url) = @_; { key => $k, title => $k, artist => '', lms_url => $url, at => 1 } };
my $alb = sub { my $u = shift; $u =~ /album:(\w+)/ ? { title => $1, artist => '' } : $u =~ /track/ ? '' : undef };
my $R = $F->can('reconcile');
my $r = $R->([ $rec->('a|', undef) ], undef, [ { url => 'x:album:a' }, { url => 'x:album:b' }, { url => 'x:track' } ], $alb, 5);
ok('first look: Lyrion\'s albums added, an existing one gains its address, nothing removed', join(',', map { "$_->{key}=" . ($_->{lms_url} // '') } @{ $r->{rows} }) eq 'a|=x:album:a,b|=x:album:b' && $r->{added} == 1 && $r->{changed});
ok('the baseline: every address, a track as ""', join(',', map { "$_=$r->{base}{$_}" } sort keys %{ $r->{base} }) eq 'x:album:a=a|,x:album:b=b|,x:track=');
my $r2 = $R->($r->{rows}, $r->{base}, [ { url => 'x:album:a' }, { url => 'x:track' } ], $alb, 6);
ok('gone from Lyrion: gone from Mallard', join(',', map { $_->{key} } @{ $r2->{rows} }) eq 'a|' && $r2->{removed} == 1);
my $r3 = $R->([ $rec->('a|', 'x:album:a') ], { 'x:album:a' => 'a|', 'x:album:a2' => 'a|' }, [ { url => 'x:album:a2' } ], $alb, 7);
ok('one of two entries for that album gone: still a favourite', @{ $r3->{rows} } == 1 && $r3->{removed} == 0);
my $r4 = $R->([], { 'x:album:a' => 'a|' }, [ { url => 'x:album:a' } ], $alb, 8);
ok('in the baseline and taken off in Mallard: not brought back', !@{ $r4->{rows} } && !$r4->{changed});
my $r5 = $R->([], {}, [ { url => 'x:wait:1' } ], $alb, 9);
ok('a streaming album still to name: left out of the baseline, counted', !@{ $r5->{rows} } && $r5->{pending} == 1 && !exists $r5->{base}{'x:wait:1'});
my $r6 = $R->([ $rec->('a|', 'x:album:a') ], undef, [], $alb, 9);
ok('a first look at an empty list removes nothing', @{ $r6->{rows} } == 1);

# ---- the pass, on Lyrion's loop ---------------------------------------------------------------------------------------
%store = (favourites => [3, { entries => [ { key => 'kid a|radiohead', title => 'Kid A', artist => 'Radiohead', at => 1 } ] }]);
@favs = ({ url => 'db:album.title=Homogenic&contributor.name=Bj%C3%B6rk', title => 'Homogenic' }, { url => 'qobuz:album:777', title => 'Kid A' },
	{ url => 'tidal://album:55', title => 'Blue Lines' });
my %askedFor;
{ no warnings qw(once redefine);
	*Plugins::MallardHelper::Ask::ask = sub { my ($c, $w, $cb) = @_; $askedFor{"@$w"}++; $cb->({ title => 'Blue Lines', artist => 'Massive Attack', image => 'https://x/c.jpg' }) };
}
$F->can('init')->(undef);
ok('Lyrion\'s Favorites and its scans listened to', join(';', map { join(',', map { @$_ } @$_) } @subs) eq 'favorites,changed;rescan,done');
$mirrored = 1; fire();
ok('while a server mirrors the store: nothing written, looked at again later', ($store{favourites}[0] == 3) && @timers == 1);
$mirrored = 0; $nested = 1; @timers = (); $F->can('soon')->(0); fire();
ok('inside Lyrion\'s own work: put off', $store{favourites}[0] == 3 && @timers == 1);
$nested = 0; fire(); fire();
ok('the TIDAL album named by its service', $askedFor{'mallard album service:tidal id:55'} == 1);
ok('then Lyrion\'s favourites are Mallard\'s', keys_() eq 'blue lines|massive attack,homogenic|bjork,kid a|radiohead');
ok('with the baseline in the same write', keys %{ doc()->{lyrion} } == 3 && doc()->{lyrion}{'tidal://album:55'} eq 'blue lines|massive attack');
my $named55 = (grep { $_->{key} =~ /^blue/ } @{ doc()->{entries} })[0];
ok('its cover and service kept', $named55->{source} eq 'tidal' && $named55->{image_key} =~ /^url-/ && $named55->{lms_url} eq 'tidal://album:55');
my $rev = $store{favourites}[0];
fire() if @timers; $F->can('soon')->(0); fire();
ok('nothing changed: nothing written', $store{favourites}[0] == $rev);

@favs = grep { $_->{url} ne 'qobuz:album:777' } @favs;
$F->can('soon')->(0); fire();
ok('removed in Lyrion (Material): removed in Mallard', keys_() eq 'blue lines|massive attack,homogenic|bjork');

# a heart tapped while the pass waited: its write is a conflict, compared again over it
{ no warnings qw(once redefine);
	my $real = \&Plugins::MallardHelper::Store::put;
	my $once = 0;
	*Plugins::MallardHelper::Store::put = sub { unless ($once++) { $store{favourites}[0]++ } $real->(@_) };
	push @favs, { url => 'qobuz:album:777', title => 'Kid A' };
	$F->can('soon')->(0); fire();
	ok('a conflict: nothing lost, looked at again soon', keys_() eq 'blue lines|massive attack,homogenic|bjork' && @timers == 1);
	fire();
	ok('and then added', keys_() eq 'blue lines|massive attack,homogenic|bjork,kid a|radiohead');
	*Plugins::MallardHelper::Store::put = $real;
}

# ---- Mallard's own changes -------------------------------------------------------------------------------------------
my @answer;
my $done = sub { @answer = @_ };
@asked = ();
push @favs, { url => 'db:album.title=Homogenic&contributor.name=Bj%c3%b6rk', title => 'Homogenic (filed twice)' };   # another escaping of it
Plugins::MallardHelper::ApiFavourites::_toggle({ title => 'Homogenic', subtitle => 'Björk', offset => 0 }, $done);
ok('Mallard\'s heart off: answered off', $answer[0] == 200 && !${ $answer[1]{favourite} } && ${ $answer[1]{lms} });
ok('every entry in Lyrion\'s Favorites that is that album deleted by its own text', !(grep { $_->{url} =~ /Homogenic/ } @favs) && @deletes == 2);
ok('and the baseline no longer has them', !grep { /Homogenic/ } keys %{ doc()->{lyrion} });
$rev = $store{favourites}[0];
$F->can('soon')->(0); fire();
ok('Lyrion\'s echo of it changes nothing', $store{favourites}[0] == $rev && keys_() !~ /homogenic/);

Plugins::MallardHelper::ApiFavourites::_toggle({ title => 'Homogenic', subtitle => 'Björk', offset => 0 }, $done);
ok('Mallard\'s heart on: in Lyrion\'s Favorites once', (grep { $_->{url} =~ /Homogenic/ } @favs) == 1 && ${ $answer[1]{favourite} });
ok('and in the baseline', doc()->{lyrion}{'db:album.title=Homogenic&contributor.name=Björk'} eq 'homogenic|bjork');
$rev = $store{favourites}[0];
$F->can('soon')->(0); fire();
ok('its echo changes nothing either', $store{favourites}[0] == $rev);

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
