#!/usr/bin/perl
# Singles on Home (owner, 12 Dec, item 286; HomeSingles.pm, ApiBrowse.pm, ApiRadio.pm, ApiSettings.pm): Home's rows and the
# random walls leave out a release Lyrion calls a single unless Settings → Home Screen → Singles on Home is on. Only Lyrion's
# release type counts (an album with none is an album; an EP is not a single); the Library and Focus → Types still see them.
use strict;
use warnings;
no warnings qw(redefine once);
use FindBin;
use JSON::PP ();

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }

my (%doc, $mirrored);
BEGIN {
	$INC{$_} = 1 for map { "Plugins/MallardHelper/$_.pm" } qw(Index Store);
	unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh };
}
{ package Plugins::MallardHelper::Store;
  my %rev;
  sub doc { ($doc{ $_[0] }, $rev{ $_[0] } || 1) } sub view { ($doc{ $_[0] }, $rev{ $_[0] } || 1) } sub mirrored { $mirrored }
  sub put { my ($n, $d, $r) = @_; return undef if ($r // 0) != ($rev{$n} || 1); $doc{$n} = $d; $rev{$n} = ($rev{$n} || 1) + 1 } }
{ package Plugins::MallardHelper::Index; our $IX; sub ready { $_[0]->($IX) } sub current { $IX } }
# Lyrion's genre query: every album of the library under "Pop"
my @lyrionRows;
{ package Res; sub getResult { my ($s, $k) = @_; $s->{$k} } }
{ package Slim::Control::Request;
  sub executeRequest { my (undef, $c) = @_;
	return bless({ genres_loop => [ { id => 7, genre => 'Pop' } ] }, 'Res') if $c->[0] eq 'genres';
	return bless({ count => 0 + @lyrionRows, albums_loop => [ @lyrionRows ] }, 'Res') if $c->[0] eq 'albums';
	return undef } }

require Plugins::MallardHelper::HomeSingles;
require Plugins::MallardHelper::ApiBrowse;
require Plugins::MallardHelper::ApiRadio;
require Plugins::MallardHelper::ApiSettings;
require Plugins::MallardHelper::Views;
my $H = 'Plugins::MallardHelper::HomeSingles';
my $T = JSON::PP::true; my $F = JSON::PP::false;

# ---- what a single is ---------------------------------------------------------------------------------------------------
ok('Lyrion says single: a single', $H->can('single')->({ kinds => ['single'] }) == 1);
ok('a single that is also a compilation: still a single', $H->can('single')->({ kinds => ['single', 'compilation'] }) == 1);
ok('an EP is no single', $H->can('single')->({ kinds => ['ep'] }) == 0);
ok('no release type: an album, never guessed', $H->can('single')->({ kinds => undef }) == 0 && $H->can('single')->({}) == 0 && $H->can('single')->(undef) == 0);
ok('shown only when switched on', $H->can('shownIn')->({}) == 0 && $H->can('shownIn')->({ homeSingles => $T }) == 1 && $H->can('shownIn')->({ homeSingles => \1 }) == 1
	&& $H->can('shownIn')->({ homeSingles => $F }) == 0 && $H->can('shownIn')->({ homeSingles => 1 }) == 0 && $H->can('shownIn')->(undef) == 0);

# ---- the library: 40 albums, 10 of them singles, one EP, some with no type ---------------------------------------------
my @recs = map { +{ id => "a$_", offset => $_, title => "Album $_", subtitle => "Artist $_", year => 1990 + ($_ % 10), image_key => "k$_",
	sortTitle => "album $_", sortArtist => "artist $_", nTitle => "album$_", nArtist => "artist$_",
	kinds => ($_ % 4 == 0 ? ['single'] : $_ == 1 ? ['ep'] : $_ % 3 == 0 ? undef : ['album']) } } 0 .. 39;
my %single = map { ($_->{offset} => 1) } grep { $_->{offset} % 4 == 0 } @recs;
$Plugins::MallardHelper::Index::IX = { records => \@recs, shown => \@recs, byId => { map { ($_->{id} => $_) } @recs }, byOffset => { map { ($_->{offset} => $_) } @recs }, builtAt => 1 };
my $none = sub { !grep { $single{ $_->{offset} } } @{ $_[0] } };
my $some = sub { grep { $single{ $_->{offset} } } @{ $_[0] } };
my $call = sub { my ($fn, $q) = @_; my @got; $fn->($q, sub { @got = @_ }); @got };

ok('keep: the singles out when hidden, all when shown', @{ $H->can('keep')->(\@recs, 0) } == 30 && $none->($H->can('keep')->(\@recs, 0)) && @{ $H->can('keep')->(\@recs, 1) } == 40);

# ---- Home's rows and walls, singles hidden (the default) -----------------------------------------------------------------
# every album last played a year ago: Not played is what was played before, not since (item 312)
%doc = (settings => {}, plays => [ map { +{ ts => (time() - 365 * 86400) * 1000, album => $_->{title}, artist => $_->{subtitle}, track => 't', duration => 0 } } @recs ]);
my ($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_unplayed, { count => 96 });
ok('Not played: no single, its total without them', $code == 200 && @{ $a->{albums} } == 30 && $none->($a->{albums}) && $a->{total} == 30);

($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 96 });
ok('Random albums: today\'s set holds no single', @{ $a->{albums} } == 30 && $none->($a->{albums}) && $a->{total} == 30);
# a set kept from before the switch (singles in it) is read without them
$doc{'home-picks'} = { random => { key => Plugins::MallardHelper::ApiBrowse::dayKey(), value => [ map { "a$_" } 0 .. 11 ], at => 1 } };
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 96 });
ok('a set kept from before: its singles left out on reading', @{ $a->{albums} } == 9 && $none->($a->{albums}));
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 5, fresh => 1 });
ok('Random Album\'s fresh draw: no single', @{ $a->{albums} } == 5 && $none->($a->{albums}));
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 96, filter_type => 'decade', filter_value => '1990s' });
ok('a decade\'s wall: no single', @{ $a->{albums} } == 30 && $none->($a->{albums}) && $a->{total} == 30);
@lyrionRows = map { +{ id => "a$_" } } 0 .. 19;
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 15, filter_type => 'genre', filter_value => 'Pop' });
ok('a genre\'s wall: left out before the draw, so it still has its count', @{ $a->{albums} } == 15 && $none->($a->{albums}) && $a->{total} == 15);

# the Album of the Day: a single kept for today is picked again
$doc{'home-picks'} = { aotd => { key => Plugins::MallardHelper::ApiBrowse::dayKey(), value => 'a8', at => 1 } };
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_aotd, {});
ok('Album of the Day: a single kept for today is picked again', $a->{album} && !$single{ $a->{album}{offset} } && $doc{'home-picks'}{aotd}{value} ne 'a8');

my %picked; $picked{ Plugins::MallardHelper::ApiRadio::_unheardPick($Plugins::MallardHelper::Index::IX)->{offset} }++ for 1 .. 200;
ok('Random Album (play-unheard, the phone\'s list): never a single', !grep { $single{$_} } keys %picked);

# Home's Library row: home=1 is the Library's own Types "!single", and never passed on
my $hq = $H->can('query')->({ home => '1', sort => 'added', dir => 'desc' });
ok('the Library row\'s query: Types "!single", no home', !exists $hq->{home} && ref $hq->{type} eq 'ARRAY' && "@{ $hq->{type} }" eq '!single' && $hq->{sort} eq 'added');
ok('a query with Types already keeps them', "@{ $H->can('query')->({ home => ['1'], type => 'live' })->{type} }" eq 'live !single');
my $lib = { sort => 'album' };
ok('the Library itself (no home) is left as it is', $H->can('query')->($lib) == $lib);
my $view = Plugins::MallardHelper::Views::libraryView($Plugins::MallardHelper::Index::IX, $hq, [], 0);
ok('the Library row: every album but the singles, untyped ones included', @$view == 30 && $none->($view) && grep { !defined $_->{kinds} } @$view);
ok('the Library wall still shows the singles', @{ Plugins::MallardHelper::Views::libraryView($Plugins::MallardHelper::Index::IX, $lib, [], 0) } == 40);

# ---- Settings → Home Screen → Singles on Home -------------------------------------------------------------------------
($code, $a) = $call->(\&Plugins::MallardHelper::ApiSettings::_singles, {});
ok('the switch: off unless switched on', $code == 200 && !${ $a->{show} });
($code, $a) = $call->(\&Plugins::MallardHelper::ApiSettings::_setSingles, { show => 'yes' });
ok('a switch that is not true or false: 400', $code == 400);
$doc{'home-picks'} = { random => { key => Plugins::MallardHelper::ApiBrowse::dayKey(), value => ['a1'], at => 1 } };
($code, $a) = $call->(\&Plugins::MallardHelper::ApiSettings::_setSingles, { show => $T });
ok('switched on: stored, answered, today\'s random set drawn again', $code == 200 && ${ $a->{show} } && ${ $doc{settings}{homeSingles} } && !exists $doc{'home-picks'}{random});

($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_unplayed, { count => 96 });
ok('shown: Not played has them again', @{ $a->{albums} } == 40 && $some->($a->{albums}));
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 96 });
ok('shown: the random set has them again', @{ $a->{albums} } == 40 && $some->($a->{albums}));
($code, $a) = $call->(\&Plugins::MallardHelper::ApiBrowse::_random, { count => 20, filter_type => 'genre', filter_value => 'Pop' });
ok('shown: a genre\'s wall as before, Lyrion\'s total', @{ $a->{albums} } == 20 && $a->{total} == 20);
ok('shown: the Library row as the Library', !exists $H->can('query')->({ home => '1' })->{type});

$mirrored = 1;
($code, $a) = $call->(\&Plugins::MallardHelper::ApiSettings::_setSingles, { show => $F });
ok('while a server mirrors the store: 409, nothing stored', $code == 409 && ${ $doc{settings}{homeSingles} });

print "\n$pass passed, $fail failed\n";
exit($fail ? 1 : 0);
