package Plugins::MallardHelper::ApiTimeMachine;

# AUDIO TIME-MACHINE ON HOME, PER PLAYER (bug-list item 311; TimeMachine.pm says which and why):
#   GET  /mallard/api/lms/player/<id>/timemachine   TimeMachine out: { have, active, note, tiles }
#   POST /mallard/api/lms/player/<id>/timemachine   { play: <tile id> | "stop" }
# Asked `can` first: Lyrion closes on a command it can't dispatch, so a Lyrion without the plugin is `have: false`, never asked.

use strict;
use Plugins::MallardHelper::Ask;
use Plugins::MallardHelper::TimeMachine;

sub patterns { (['GET', qr{^lms/player/([^/]+)/timemachine$}, \&_get], ['POST', qr{^lms/player/([^/]+)/timemachine$}, \&_set]) }

sub _client { Slim::Player::Client::getClient(shift) }

# The tile each player was last started on here: its status says "station", never which.
my %LAST;

# Whether Lyrion has Audio Time-Machine's commands at all: 1 or 0.
sub _has {
	my $c = shift;
	my $can = eval { Slim::Control::Request::executeRequest($c, ['can', 'audiotimemachine', 'status', '?']) };
	return $can && !$can->isStatusError && $can->getResult('_can') ? 1 : 0;
}

sub _get {
	my ($q, $done, $id) = @_;
	my $c = _client($id) or return $done->(404, { error => 'No such player' });
	return $done->(200, Plugins::MallardHelper::TimeMachine::out(0)) unless _has($c);
	Plugins::MallardHelper::Ask::ask($c, ['audiotimemachine', 'status'], sub {
		my ($r, $err) = @_;
		$done->(200, Plugins::MallardHelper::TimeMachine::out(1, $err ? {} : $r, undef, $LAST{$id}));
	});
}

sub _set {
	my ($q, $done, $id) = @_;
	my $c = _client($id) or return $done->(404, { error => 'No such player' });
	my $words = Plugins::MallardHelper::TimeMachine::words($q->{play});
	return $done->(400, { error => 'play (a tile id, or stop) required' }) unless $words;
	return $done->(503, { error => "Audio Time-Machine isn\x{2019}t in Lyrion", unavailable => \1 }) unless _has($c);
	Plugins::MallardHelper::Ask::ask($c, ['audiotimemachine', @$words], sub {
		my ($r, $err) = @_;
		return $done->(503, { error => 'Audio Time-Machine could not start it', unavailable => \1 }) if $err;
		$LAST{$id} = $q->{play};
		$done->(200, { ok => \1 });
	});
}

1;
