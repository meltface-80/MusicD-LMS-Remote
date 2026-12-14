#!/usr/bin/perl
# Lyrion's own mixes (item 297; Mixes.pm, ApiMixes.pm): Random Mix's modes and the one playing, the Dynamic Playlists
# plugin's lists by category (those that ask for choices left to Lyrion, counted), and the commands each tap sends — on
# stand-ins for Lyrion's dispatcher: a plugin Lyrion lacks is `have: false` and is never asked.
use strict;
use warnings;
use FindBin;
BEGIN { unshift @INC, sub { my (undef, $f) = @_; return unless $f =~ m{^Plugins/MallardHelper/(.+)$}; open(my $fh, '<', "$FindBin::Bin/../MallardHelper/$1") or return; return $fh } }

# ---- Lyrion, stood in ----------------------------------------------------------------------------------------------------
our (%HAS, @SENT, %ANSWER);
BEGIN {
	package FakeReq;
	sub new { my ($c, %a) = @_; bless {%a}, $c }
	sub isStatusError { $_[0]{err} }
	sub getResult { $_[0]{res}{ $_[1] } }
	sub getResults { $_[0]{res} }
	package Slim::Player::Client;
	sub getClient { $_[0] eq 'p1' ? bless({}, 'FakeClient') : undef }
	package Slim::Control::Request;
	sub executeRequest {
		my ($c, $words) = @_;
		if ($words->[0] eq 'can') { my @w = @$words[1 .. $#$words - 1]; return FakeReq->new(res => { _can => ($HAS{ $w[0] } ? 1 : 0) }) }
		push @SENT, join ' ', @$words;
		return FakeReq->new(res => $ANSWER{ $words->[0] . ' ' . ($words->[1] // '') } || {});
	}
	package Plugins::MallardHelper::Ask;
	$INC{'Plugins/MallardHelper/Ask.pm'} = 1;
	sub ask { my ($c, $words, $cb) = @_; my $r = Slim::Control::Request::executeRequest($c, $words); $cb->($r->getResults) }
	package main;
}
use Plugins::MallardHelper::Mixes;
use Plugins::MallardHelper::ApiMixes;

my ($pass, $fail) = (0, 0);
sub ok { my ($label, $cond) = @_; if ($cond) { $pass++; print "  [PASS] $label\n" } else { $fail++; print "  [FAIL] $label\n" } }
sub call { my ($fn, $q, $id) = @_; my @got; $fn->($q, sub { @got = @_ }, $id); return @got }   # a handler is (q, done, id)

# ---- the pure part --------------------------------------------------------------------------------------------------------
my $r = Plugins::MallardHelper::Mixes::randomOut(1, 'album');
ok('Random Mix: its four modes, Lyrion\'s order', join(',', map { $_->{id} } @{ $r->{modes} }) eq 'track,contributor,album,year' && $r->{modes}[0]{label} eq 'Songs');
ok('Random Mix: the mix playing', $r->{active} eq 'album' && ${ $r->{have} } == 1);
ok('Random Mix: none playing, or one Mallard doesn\'t offer', !defined Plugins::MallardHelper::Mixes::randomOut(1, '')->{active} && !defined Plugins::MallardHelper::Mixes::randomOut(1, 'work')->{active});
my $PL = { count => 4, playlists => {
	'dpl_b' => { name => 'Rainy <b>day</b> &amp; night', playlistcategory => 'Songs' },
	'dpl_a' => { name => 'Never played', playlistcategory => 'Albums' },
	'dpl_g' => { name => 'By genre', playlistcategory => 'Songs', parameters => { 1 => { id => 1, type => 'genre', name => 'Genre' } } },
	'dpl_x' => { name => '  ', playlistcategory => 'Songs' },
	'dpl_c' => { name => 'Also albums', playlistcategory => 'albums' },
} };
my $d = Plugins::MallardHelper::Mixes::dynamicOut(1, $PL, 'dpl_b');
ok('Dynamic Playlists: by category, then name', join(',', map { $_->{id} } @{ $d->{playlists} }) eq 'dpl_c,dpl_a,dpl_b');
ok('Dynamic Playlists: a name\'s HTML out', $d->{playlists}[2]{name} eq 'Rainy day & night' && $d->{playlists}[2]{category} eq 'Songs');
ok('Dynamic Playlists: one asking for choices is left to Lyrion, counted', $d->{more} == 1 && !grep { $_->{id} eq 'dpl_g' } @{ $d->{playlists} });
ok('Dynamic Playlists: the one playing', $d->{active} eq 'dpl_b' && !defined Plugins::MallardHelper::Mixes::dynamicOut(1, $PL, 0)->{active});
ok('Dynamic Playlists: an answer of nothing is none', @{ Plugins::MallardHelper::Mixes::dynamicOut(1, undef, undef)->{playlists} } == 0);

# ---- the routes -------------------------------------------------------------------------------------------------------------
%HAS = (randomplayisactive => 1, randomplay => 1, dynamicplaylist => 1);
%ANSWER = ('randomplayisactive ' => { _randomplayisactive => 'track' }, 'dynamicplaylist playlists' => $PL, 'dynamicplaylist isactive' => { _isactive => 'dpl_a' });
my ($st, $out) = call(\&Plugins::MallardHelper::ApiMixes::_get, {}, 'p1');
ok('GET: both, as Lyrion says', $st == 200 && $out->{random}{active} eq 'track' && ${ $out->{dynamic}{have} } && $out->{dynamic}{active} eq 'dpl_a' && @{ $out->{dynamic}{playlists} } == 3);
%HAS = (randomplayisactive => 1, randomplay => 1); @SENT = ();
($st, $out) = call(\&Plugins::MallardHelper::ApiMixes::_get, {}, 'p1');
ok('GET: no Dynamic Playlists plugin: have false, never asked', $st == 200 && !${ $out->{dynamic}{have} } && !grep { /^dynamicplaylist/ } @SENT);
($st) = call(\&Plugins::MallardHelper::ApiMixes::_get, {}, 'nobody');
ok('GET: a player Lyrion doesn\'t know', $st == 404);

%HAS = (randomplay => 1, dynamicplaylist => 1);
my %TAP = ('{"random":"album"}' => 'randomplay album', '{"random":"stop"}' => 'randomplay disable', '{"dynamic":"dpl_a"}' => 'dynamicplaylist playlist play playlistid:dpl_a',
	'{"dynamic":"stop"}' => 'dynamicplaylist playlist stop');
for my $body (sort keys %TAP) {
	@SENT = ();
	my $q = { $body =~ /"(\w+)":"([^"]+)"/ };
	($st) = call(\&Plugins::MallardHelper::ApiMixes::_set, $q, 'p1');
	ok("POST $body sends `$TAP{$body}`", $st == 200 && "@SENT" eq $TAP{$body});
}
@SENT = ();
($st) = call(\&Plugins::MallardHelper::ApiMixes::_set, { random => 'disable; rm' }, 'p1');
ok('POST: a mode Mallard doesn\'t offer is refused, nothing sent', $st == 400 && !@SENT);
%HAS = ();
($st) = call(\&Plugins::MallardHelper::ApiMixes::_set, { dynamic => 'dpl_a' }, 'p1');
ok('POST: a plugin Lyrion lacks: 503, nothing sent', $st == 503 && !@SENT);

print "\n$pass/" . ($pass + $fail) . " mix tests passed.\n";
exit($fail ? 1 : 0);
