package Plugins::MallardHelper::ApiMixes;

# LYRION'S OWN MIXES, PER PLAYER (bug-list item 297; Mixes.pm says which and why):
#   GET  /mallard/api/lms/player/<id>/mixes   { random: Mixes randomOut, dynamic: Mixes dynamicOut }
#   POST /mallard/api/lms/player/<id>/mixes   { random: <mode> | "stop" } or { dynamic: <playlist id> | "stop" }
# A plugin Lyrion hasn't got (or has switched off) can't dispatch its command: it is `have: false`, never an error.

use strict;
use Plugins::MallardHelper::Ask;
use Plugins::MallardHelper::Mixes;

sub patterns { (['GET', qr{^lms/player/([^/]+)/mixes$}, \&_get], ['POST', qr{^lms/player/([^/]+)/mixes$}, \&_set]) }

sub _client { Slim::Player::Client::getClient(shift) }

# [cb]->(have, results): whether Lyrion has [words]' command for [c] at all, and what it answered.
sub _try {
	my ($c, $words, $cb) = @_;
	my $can = eval { Slim::Control::Request::executeRequest($c, ['can', @$words, '?']) };
	return $cb->(0, {}) if $can && !$can->isStatusError && !$can->getResult('_can');   # never asked: Lyrion closes on what it can't dispatch
	Plugins::MallardHelper::Ask::ask($c, $words, sub { my ($r, $err) = @_; $cb->($err ? 0 : 1, $r || {}) });
}

sub _get {
	my ($q, $done, $id) = @_;
	my $c = _client($id) or return $done->(404, { error => 'No such player' });
	_try($c, ['randomplayisactive'], sub {
		my ($rHave, $r) = @_;
		_try($c, ['dynamicplaylist', 'playlists', 0, 500], sub {
			my ($dHave, $d) = @_;
			return $done->(200, { random => Plugins::MallardHelper::Mixes::randomOut($rHave, $r->{_randomplayisactive}),
				dynamic => Plugins::MallardHelper::Mixes::dynamicOut(0, {}, undef) }) unless $dHave;
			_try($c, ['dynamicplaylist', 'isactive'], sub {
				my (undef, $a) = @_;
				$done->(200, { random => Plugins::MallardHelper::Mixes::randomOut($rHave, $r->{_randomplayisactive}),
					dynamic => Plugins::MallardHelper::Mixes::dynamicOut(1, $d, $a->{_isactive}) });
			});
		});
	});
}

sub _set {
	my ($q, $done, $id) = @_;
	my $c = _client($id) or return $done->(404, { error => 'No such player' });
	my ($rm, $dp) = map { defined $_ && !ref $_ ? "$_" : undef } ($q->{random}, $q->{dynamic});
	my $words = defined $rm ? ($rm eq 'stop' ? ['randomplay', 'disable'] : Plugins::MallardHelper::Mixes::isMode($rm) ? ['randomplay', $rm] : undef)
		: defined $dp && length $dp ? ($dp eq 'stop' ? ['dynamicplaylist', 'playlist', 'stop'] : ['dynamicplaylist', 'playlist', 'play', "playlistid:$dp"])
		: undef;
	return $done->(400, { error => 'random (a mode, or stop) or dynamic (a playlist id, or stop) required' }) unless $words;
	_try($c, $words, sub {
		my ($ok) = @_;
		$ok ? $done->(200, { ok => \1 }) : $done->(503, { error => 'Lyrion could not start it', unavailable => \1 });
	});
}

1;
